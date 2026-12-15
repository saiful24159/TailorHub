import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const storeId = Deno.env.get("SSLCOMMERZ_STORE_ID")!;
const storePassword = Deno.env.get("SSLCOMMERZ_STORE_PASSWORD")!;
const appUrl = Deno.env.get("APP_BASE_URL") ?? "https://example.com";
const isLive = Deno.env.get("SSLCOMMERZ_IS_LIVE") === "true";
const admin = createClient(supabaseUrl, serviceKey, { auth: { persistSession: false } });
const go = (path: string) => Response.redirect(new URL(path, appUrl), 303);

Deno.serve(async (req) => {
  if (req.method !== "POST" && req.method !== "GET") return new Response("Method not allowed", { status: 405 });
  try {
    const params = req.method === "POST" ? new URLSearchParams(await req.text()) : new URL(req.url).searchParams;
    const tranId = params.get("tran_id") ?? "";
    const valId = params.get("val_id") ?? "";
    const status = (params.get("status") ?? "").toUpperCase();
    if (!tranId) return go("/payment.html?result=invalid");

    const { data: txn, error: txnError } = await admin.from("payment_transactions")
      .select("id,order_id,amount,status,provider_reference")
      .eq("provider", "sslcommerz").eq("provider_reference", tranId).maybeSingle();
    if (txnError || !txn) return go("/payment.html?result=not-found");
    if (txn.status === "paid") return go("/payment.html?result=success");

    if (status !== "VALID" && status !== "VALIDATED") {
      await admin.from("payment_transactions").update({
        status: "failed", gateway_response: { callback_status: status || "UNKNOWN" },
      }).eq("id", txn.id);
      return go("/payment.html?result=failed");
    }
    if (!valId || !storeId || !storePassword) return go("/payment.html?result=verification-error");

    const validationBase = isLive ? "https://securepay.sslcommerz.com" : "https://sandbox.sslcommerz.com";
    const validationUrl = new URL("/validator/api/validationserverAPI.php", validationBase);
    validationUrl.searchParams.set("val_id", valId);
    validationUrl.searchParams.set("store_id", storeId);
    validationUrl.searchParams.set("store_passwd", storePassword);
    validationUrl.searchParams.set("v", "1");
    validationUrl.searchParams.set("format", "json");
    const response = await fetch(validationUrl);
    const validation = await response.json();
    const validStatus = String(validation.status ?? "").toUpperCase();
    const paidAmount = Number(validation.amount);
    const paidCurrency = String(validation.currency ?? "").toUpperCase();
    if (!response.ok || (validStatus !== "VALID" && validStatus !== "VALIDATED") ||
        String(validation.tran_id ?? "") !== tranId || paidCurrency !== "BDT" ||
        !Number.isFinite(paidAmount) || Math.abs(paidAmount - Number(txn.amount)) > 0.01) {
      await admin.from("payment_transactions").update({
        status: "failed", gateway_response: { validation_status: validStatus, validation_error: "Validation mismatch" },
      }).eq("id", txn.id);
      return go("/payment.html?result=verification-error");
    }

    const { data: order, error: orderError } = await admin.from("orders")
      .select("id,payment_status,total,currency").eq("id", txn.order_id).maybeSingle();
    if (orderError || !order || order.currency !== "BDT" ||
        Math.abs(Number(order.total) - paidAmount) > 0.01) return go("/payment.html?result=order-mismatch");

    const { error: paymentUpdateError } = await admin.from("payment_transactions").update({
      status: "paid",
      gateway_response: {
        validation_status: validStatus, validation_id: valId,
        bank_tran_id: validation.bank_tran_id ?? null,
        card_type: validation.card_type ?? null, currency: paidCurrency, amount: paidAmount,
      },
    }).eq("id", txn.id);
    if (paymentUpdateError) return go("/payment.html?result=update-error");

    const { error: orderUpdateError } = await admin.from("orders").update({
      payment_status: "paid", updated_at: new Date().toISOString(),
    }).eq("id", order.id).neq("payment_status", "paid");
    if (orderUpdateError) return go("/payment.html?result=update-error");
    return go("/payment.html?result=success");
  } catch (_error) {
    return go("/payment.html?result=error");
  }
});
