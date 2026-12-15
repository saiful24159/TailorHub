# TailorHub payment setup (SSLCOMMERZ first)

## Current status
This is a server-side integration foundation, not an activated live gateway. You still need an approved SSLCOMMERZ merchant account, credentials, Supabase deployment/configuration, and end-to-end testing. Do not accept real customer money until those steps pass.

## Merchant onboarding
Official requirements: https://sslcommerz.com/onboarding-requirements/
Application portal: https://join.sslcommerz.com/
Ask SSLCOMMERZ to confirm in writing:
- Whether your Bangladesh tailoring marketplace can be onboarded under your exact business structure.
- Which documents are required for your case.
- Whether your personal DBBL savings account is accepted for settlement (do not assume it is).
- Whether marketplace sellers can receive split/delayed settlement, and whether an escrow-like service is contractually available.
- Whether refunds can be initiated by API, refund timing/fees, current setup and transaction fees, and settlement schedule.

Their published proprietorship checklist currently includes an updated trade license, business bank account and cheque leaf, signatory NID/photo, TIN and merchant enrollment form. Confirm the current checklist directly before paying any fee.

## Supabase migration
After the existing schema and migrations 002 and 003 have been reviewed/applied, run:
supabase/migrations/004_sslcommerz_payment_foundation.sql

## Edge Function secrets
In Supabase Dashboard -> Edge Functions -> Secrets, configure:
- SSLCOMMERZ_STORE_ID
- SSLCOMMERZ_STORE_PASSWORD
- SSLCOMMERZ_IS_LIVE = false for sandbox; true only after approval and testing.
- APP_BASE_URL = your deployed HTTPS website URL.

Supabase provides SUPABASE_URL, SUPABASE_ANON_KEY, and SUPABASE_SERVICE_ROLE_KEY to Edge Functions. If manual configuration is required, service-role key belongs only in Edge Function secrets. Never put it in browser JavaScript, GitHub, or chat.

## Deploy
From the project root, deploy:
- supabase functions deploy payment-init
- supabase functions deploy payment-callback

Callback endpoint:
https://YOUR_PROJECT_REF.supabase.co/functions/v1/payment-callback

Initializer endpoint:
https://YOUR_PROJECT_REF.supabase.co/functions/v1/payment-init

## Payment flow
1. Authenticated customer selects an existing unpaid order.
2. Browser calls payment-init with only the order ID.
3. Server checks the logged-in customer owns the order and reads the total from the database.
4. Server creates a hosted checkout session.
5. Customer pays on the provider's hosted page.
6. Provider callback is validated server-to-server; transaction ID, amount and BDT currency are checked.
7. Only then is the transaction and order marked paid.
8. Seller workflow blocks production unless payment status is paid.

## Not implemented yet
- Complete cart/checkout/order creation UI.
- Actual refund API execution and provider refund webhook reconciliation.
- Marketplace split settlement/escrow and seller payouts.
- Customer evidence uploads and delivery confirmation proof.
- Live merchant approval and production testing.

## Security
- Never trust a browser success URL as proof of payment.
- Never store card numbers, CVV, gateway passwords or service-role keys in browser code or database.
- Start with sandbox credentials.
- COD is not supported.
