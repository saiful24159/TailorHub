-- TailorHub migration 003: prepaid delivery commitments and 24-hour claims.
-- Apply only after schema.sql and migrations/002_security_hardening.sql.
-- This records refund decisions/ledger entries; it does NOT move money or integrate a gateway.

do $$ begin
  create type public.refund_request_status as enum
    ('submitted','under_review','evidence_requested','approved','rejected','refund_processing','refunded');
exception when duplicate_object then null; end $$;

alter table public.orders
  add column if not exists promised_delivery_at timestamptz,
  add column if not exists delivered_at timestamptz,
  add column if not exists complaint_deadline_at timestamptz,
  add column if not exists seller_accepted_at timestamptz;

create table if not exists public.refund_requests (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete restrict,
  customer_id uuid not null references public.profiles(id) on delete restrict,
  seller_id uuid references public.profiles(id) on delete set null,
  reason_code text not null check (reason_code in
    ('defective','wrong_item','wrong_fabric_color_design','missing_item','seller_late','other')),
  description text not null,
  evidence_urls text[] not null default '{}',
  status public.refund_request_status not null default 'submitted',
  requested_amount numeric(12,2) not null check (requested_amount >= 0),
  approved_amount numeric(12,2),
  admin_note text,
  decided_by uuid references public.profiles(id),
  decided_at timestamptz,
  provider_refund_reference text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create unique index if not exists one_open_refund_request_per_order
  on public.refund_requests(order_id)
  where status in ('submitted','under_review','evidence_requested','approved','refund_processing');

create table if not exists public.seller_ledger (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null references public.profiles(id) on delete restrict,
  order_id uuid references public.orders(id) on delete restrict,
  refund_request_id uuid references public.refund_requests(id) on delete restrict,
  entry_type text not null check (entry_type in
    ('seller_refund_debit','commission_reversal','additional_penalty','payout_credit','manual_adjustment')),
  amount numeric(12,2) not null check (amount >= 0),
  note text not null,
  created_by uuid references public.profiles(id),
  created_at timestamptz not null default now()
);

create table if not exists public.admin_audit_log (
  id uuid primary key default gen_random_uuid(),
  admin_id uuid not null references public.profiles(id),
  action text not null,
  target_type text not null,
  target_id uuid,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists refund_requests_customer_idx on public.refund_requests(customer_id,created_at desc);
create index if not exists refund_requests_seller_idx on public.refund_requests(seller_id,created_at desc);
create index if not exists seller_ledger_seller_idx on public.seller_ledger(seller_id,created_at desc);

alter table public.refund_requests enable row level security;
alter table public.seller_ledger enable row level security;
alter table public.admin_audit_log enable row level security;

drop policy if exists "customer read own refund requests" on public.refund_requests;
create policy "customer read own refund requests" on public.refund_requests
  for select using (customer_id = auth.uid() or public.is_admin());
drop policy if exists "seller read assigned refund requests" on public.refund_requests;
create policy "seller read assigned refund requests" on public.refund_requests
  for select using (seller_id = auth.uid() or public.is_admin());

drop policy if exists "seller read own ledger" on public.seller_ledger;
create policy "seller read own ledger" on public.seller_ledger
  for select using (seller_id = auth.uid() or public.is_admin());

drop policy if exists "admin read audit log" on public.admin_audit_log;
create policy "admin read audit log" on public.admin_audit_log
  for select using (public.is_admin());

-- Set delivery timestamps from the trusted database clock, not the browser.
create or replace function public.track_order_delivery_timestamps()
returns trigger language plpgsql security definer set search_path = public
as $$
begin
  if new.status = 'delivered' and old.status is distinct from 'delivered' then
    new.delivered_at := now();
    new.complaint_deadline_at := now() + interval '24 hours';
  end if;
  if new.seller_id is not null and new.seller_accepted_at is null
     and new.status in ('confirmed','measurement_review','stitching','quality_check','ready','dispatched') then
    new.seller_accepted_at := now();
  end if;
  return new;
end;
$$;
drop trigger if exists track_order_delivery_timestamps_trigger on public.orders;
create trigger track_order_delivery_timestamps_trigger
before update on public.orders
for each row execute procedure public.track_order_delivery_timestamps();

-- Customer can lodge a claim within 24 hours of database-recorded delivery.
-- A late-delivery claim can be filed before delivery once the promised deadline has passed.
create or replace function public.submit_refund_request(
  p_order_id uuid,
  p_reason_code text,
  p_description text,
  p_evidence_urls text[] default '{}'
)
returns uuid language plpgsql security definer set search_path = public
as $$
declare
  v_order public.orders%rowtype;
  v_request_id uuid;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select * into v_order from public.orders
    where id = p_order_id and customer_id = auth.uid() for update;
  if not found then raise exception 'Order not found'; end if;
  if v_order.payment_status <> 'paid' then raise exception 'Only paid orders can be refunded'; end if;
  if v_order.status = 'delivered' then
    if v_order.delivered_at is null or now() > v_order.delivered_at + interval '24 hours' then
      raise exception 'The 24-hour complaint window has ended';
    end if;
  elsif p_reason_code = 'seller_late' then
    if v_order.promised_delivery_at is null or now() <= v_order.promised_delivery_at then
      raise exception 'The promised delivery deadline has not passed';
    end if;
  else
    raise exception 'Delivery must be completed before reporting a garment issue';
  end if;
  if p_reason_code not in ('defective','wrong_item','wrong_fabric_color_design','missing_item','seller_late','other') then
    raise exception 'Invalid complaint reason';
  end if;
  if length(trim(coalesce(p_description,''))) < 10 then
    raise exception 'Please describe the issue in at least 10 characters';
  end if;
  insert into public.refund_requests(order_id,customer_id,seller_id,reason_code,description,evidence_urls,requested_amount)
  values (v_order.id,auth.uid(),v_order.seller_id,p_reason_code,trim(p_description),coalesce(p_evidence_urls,'{}'),v_order.total)
  returning id into v_request_id;
  update public.refund_requests set status='under_review', updated_at=now() where id=v_request_id;
  return v_request_id;
end;
$$;
revoke all on function public.submit_refund_request(uuid,text,text,text[]) from public;
grant execute on function public.submit_refund_request(uuid,text,text,text[]) to authenticated;

-- Admin decision records the full refund and seller-side accounting only.
-- A payment provider's server-side refund API/webhook must perform and confirm the actual money movement.
create or replace function public.admin_decide_refund(
  p_request_id uuid,
  p_approve boolean,
  p_admin_note text,
  p_additional_penalty numeric default 0
)
returns void language plpgsql security definer set search_path = public
as $$
declare
  v_req public.refund_requests%rowtype;
  v_order public.orders%rowtype;
  v_commission numeric(12,2);
  v_seller_share numeric(12,2);
begin
  if not public.is_admin() then raise exception 'Administrator access required'; end if;
  if p_additional_penalty < 0 then raise exception 'Penalty cannot be negative'; end if;
  select * into v_req from public.refund_requests where id=p_request_id for update;
  if not found then raise exception 'Refund request not found'; end if;
  if v_req.status not in ('submitted','under_review','evidence_requested') then
    raise exception 'This request has already been decided or processed';
  end if;
  select * into v_order from public.orders where id=v_req.order_id for update;
  if p_approve then
    v_commission := round(v_order.subtotal * coalesce((
      select sp.commission_percent / 100 from public.seller_profiles sp where sp.user_id=v_order.seller_id
    ),0),2);
    v_seller_share := greatest(0, v_order.total - v_commission);
    update public.refund_requests
      set status='approved', approved_amount=v_order.total, admin_note=p_admin_note,
          decided_by=auth.uid(), decided_at=now(), updated_at=now()
      where id=p_request_id;
    update public.orders set status='cancelled' where id=v_order.id and status <> 'cancelled';
    insert into public.seller_ledger(seller_id,order_id,refund_request_id,entry_type,amount,note,created_by)
      values (v_order.seller_id,v_order.id,p_request_id,'seller_refund_debit',v_seller_share,
        'Seller share allocated to approved customer full refund; provider refund still required',auth.uid());
    if v_commission > 0 then
      insert into public.seller_ledger(seller_id,order_id,refund_request_id,entry_type,amount,note,created_by)
        values (v_order.seller_id,v_order.id,p_request_id,'commission_reversal',v_commission,
          'Platform commission reversed for approved full refund',auth.uid());
    end if;
    if p_additional_penalty > 0 then
      insert into public.seller_ledger(seller_id,order_id,refund_request_id,entry_type,amount,note,created_by)
        values (v_order.seller_id,v_order.id,p_request_id,'additional_penalty',p_additional_penalty,
          coalesce(nullif(trim(p_admin_note),''),'Additional penalty under seller agreement'),auth.uid());
    end if;
  else
    update public.refund_requests
      set status='rejected', admin_note=p_admin_note, decided_by=auth.uid(),
          decided_at=now(), updated_at=now()
      where id=p_request_id;
  end if;
  insert into public.admin_audit_log(admin_id,action,target_type,target_id,details)
  values(auth.uid(),case when p_approve then 'refund_approved' else 'refund_rejected' end,
    'refund_request',p_request_id,jsonb_build_object('note',p_admin_note,'additional_penalty',p_additional_penalty));
end;
$$;
revoke all on function public.admin_decide_refund(uuid,boolean,text,numeric) from public;
grant execute on function public.admin_decide_refund(uuid,boolean,text,numeric) to authenticated;

comment on table public.refund_requests is 'Customer refund claims. Approval is not proof that the payment provider has transferred funds.';
comment on table public.seller_ledger is 'Auditable seller accounting ledger; not a direct bank-debit instruction.';


-- Sellers must never begin work on unpaid orders.
create or replace function public.seller_update_order_status(
  p_order_id uuid,
  p_new_status public.order_status,
  p_note text default null
)
returns void language plpgsql security definer set search_path = public
as $$
declare
  v_old_status public.order_status;
  v_payment_status public.payment_status;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if not public.is_approved_seller() then raise exception 'Approved seller account required'; end if;
  select status,payment_status into v_old_status,v_payment_status
    from public.orders where id=p_order_id and seller_id=auth.uid() for update;
  if not found then raise exception 'Order not found for this seller'; end if;
  if v_payment_status <> 'paid' then raise exception 'Order must be fully paid before production'; end if;
  if p_new_status not in ('measurement_review','confirmed','stitching','quality_check','ready','dispatched','delivered','cancelled') then
    raise exception 'Invalid seller status';
  end if;
  if v_old_status in ('delivered','cancelled') then raise exception 'This order is already closed'; end if;
  update public.orders set status=p_new_status,updated_at=now() where id=p_order_id;
  insert into public.order_status_history(order_id,changed_by,status,note)
    values(p_order_id,auth.uid(),p_new_status,nullif(trim(p_note),''));
end;
$$;
revoke all on function public.seller_update_order_status(uuid,public.order_status,text) from public;
grant execute on function public.seller_update_order_status(uuid,public.order_status,text) to authenticated;
