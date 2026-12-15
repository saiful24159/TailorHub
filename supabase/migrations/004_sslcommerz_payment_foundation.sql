-- TailorHub migration 004: SSLCOMMERZ payment foundation.
-- Run after schema.sql and migrations 002 + 003.
-- Prepares records for server-side Edge Functions; does not activate a merchant account.

alter table public.payment_transactions
  drop constraint if exists payment_transactions_provider_check;

alter table public.payment_transactions
  add constraint payment_transactions_provider_check
  check (provider in ('sslcommerz','bkash','nagad','rocket','bank'));

create unique index if not exists payment_transactions_provider_reference_uidx
  on public.payment_transactions(provider, provider_reference)
  where provider_reference is not null;

create index if not exists payment_transactions_order_status_idx
  on public.payment_transactions(order_id, status, created_at desc);

comment on column public.payment_transactions.provider_reference is
  'Gateway transaction identifier. Never store gateway passwords or secret keys in this table.';
comment on column public.payment_transactions.gateway_response is
  'Sanitized gateway metadata only. Never store store_passwd, access tokens, or card data.';
