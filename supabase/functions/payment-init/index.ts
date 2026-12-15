import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": Deno.env.get("APP_BASE_URL") ?? "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);
  try {
    const authHeader = req.headers.get("Authorization");
    if (!authHeader) return json({ error: "Login required" }, 401);
    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const storeId = Deno.env.get("SSLCOMMERZ_STORE_ID");
    const storePassword = Deno.env.get("SSLCOMMERZ_STORE_PASSWORD");
    const appUrl = Deno.env.get("APP_BASE_URL");
    const isLive = Deno.env.get("SSLCOMMERZ_IS_LIVE") === "true";
    if (!storeId || !storePassword || !appUrl) return json({ error: "Payment gateway is not configured." }, 503);

    const userClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authHeader } },
      auth: { persistSession: false },
    });
    const { data: { user }, error: userError } = await userClient.auth.getUser();
    if (userError || !user) return json({ error: "Invalid login session" }, 401);

    const body = await req.json();
    const orderId = String(body.order_id ?? "");
    if (!/^[0-9a-f-]{36}$/i.test(orderId)) return json({ error: "Invalid order ID" }, 400);

    const admin = createClient(supabaseUrl, serviceKey, { auth: { persistSession: false } });
    const { data: order, error: orderError } = await admin.from("orders")
      .select("id,order_number,customer_id,total,currency,payment_status,delivery_name,delivery_phone,delivery_address,delivery_district")
      .eq("id", orderId).eq("customer_id", user.id).maybeSingle();
    if (orderError || !order) return json({ error: "Order not found" }, 404);
    if (order.payment_status === "paid") return json({ error: "This order is already paid" }, 409);
    if (order.payment_status === "refunded") return json({ error: "This order has already been refunded" }, 409);
    const amount = Number(order.total);
    if (!Number.isFinite(amount) || amount <= 0 || order.currency !== "BDT") return json({ error: "Invalid order amount or currency" }, 400);

    const tranId = "TH" + crypto.randomUUID().replaceAll("-", "").slice(0, 24);
    const base = isLive ? "https://securepay.sslcommerz.com" : "https://sandbox.sslcommerz.com";
    const callback = new URL("/functions/v1/payment-callback", supabaseUrl).toString();
    const form = new URLSearchParams({
      store_id: storeId, store_passwd: storePassword, total_amount: amount.toFixed(2),
      currency: "BDT", tran_id: tranId, success_url: callback, fail_url: callback,
      cancel_url: callback, ipn_url: callback,
      cus_name: String(order.delivery_name || user.user_metadata?.full_name || "TailorHub Customer").slice(0, 60),
      cus_email: String(user.email || "customer@example.com").slice(0, 60),
      cus_phone: String(order.delivery_phone || "00000000000").slice(0, 20),
      cus_add1: String(order.delivery_address || "Bangladesh").slice(0, 100),
      cus_city: String(order.delivery_district || "Bangladesh").slice(0, 50),
      cus_country: "Bangladesh", shipping_method: "NO",
      product_name: "TailorHub custom clothing order", product_category: "Tailoring",
      product_profile: "physical-goods", num_of_item: "1",
      value_a: order.id, value_b: order.order_number,
    });
    const gatewayResponse = await fetch(base + "/gwprocess/v4/api.php", {
      method: "POST", headers: { "Content-Type": "application/x-www-form-urlencoded" }, body: form,
    });
    const gateway = await gatewayResponse.json();
    if (!gatewayResponse.ok || gateway.status !== "SUCCESS" || !gateway.GatewayPageURL)
      return json({ error: "Gateway could not create checkout session." }, 502);

    const { error: insertError } = await admin.from("payment_transactions").insert({
      order_id: order.id, provider: "sslcommerz", provider_reference: tranId,
      amount, status: "pending",
      gateway_response: { sessionkey: gateway.sessionkey ?? null, status: gateway.status },
    });
    if (insertError) return json({ error: "Could not save payment session." }, 500);
    return json({ checkout_url: gateway.GatewayPageURL, transaction_id: tranId });
  } catch (_error) {
    return json({ error: "Unexpected payment setup error." }, 500);
  }
});
