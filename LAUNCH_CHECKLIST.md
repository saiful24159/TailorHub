# TailorHub — launch checklist

This checklist separates code already present from actions that require the project owner's accounts, choices, or credentials.

## Present in this repository
- Customer account dashboard (account.html).
- Seller dashboard (seller-dashboard.html) with order status updates, refund claim visibility, and seller ledger readout.
- Protected Super Admin dashboard (admin-dashboard.html) for seller review and refund decisions.
- Customer refund/complaint page (customer-refunds.html).
- Migration 003 for delivery timestamps, 24-hour claims, refund decisions, seller ledger, and admin audit log.
- Responsive Bengali storefront prototype (index.html).
- Initial Supabase schema and Row Level Security policies (supabase/schema.sql).
- Security hardening migration (supabase/migrations/002_security_hardening.sql).
- Example browser configuration (supabase-client.example.js).
- Setup instructions (SETUP.md).

## Must be completed before real customers or orders
- [ ] Create a Supabase project and run, in order: supabase/schema.sql, migrations/002_security_hardening.sql, then migrations/003_prepaid_refunds_and_delivery.sql.
- [ ] Test SQL execution and every RLS policy using customer, seller, and admin test accounts.
- [ ] Configure authentication (phone/email verification, password reset, session handling).
- [ ] Connect the storefront forms and product catalog to Supabase; current forms are demo-only.
- [ ] Build customer account, measurement save/edit, cart, checkout, and order-history screens.
- [ ] Build seller application, approval, product management, and order-workflow screens.
- [ ] Build a protected Super Admin dashboard and secure initial admin provisioning.
- [ ] Configure image storage with private access rules and upload limits.
- [ ] Decide delivery fees, service areas, return/cancellation rules, seller commission, and terms/privacy notices.
- [ ] Add a compliant prepaid payment provider with server-side payment initiation, signed callback/webhook verification, and provider refund API/webhook. Do not mark payments paid from browser code.
- [ ] Obtain provider-approved marketplace settlement/escrow or another compliant payout arrangement before holding customer funds or promising seller payout after delivery.
- [ ] Define seller penalty schedule and seller agreement; ledger entries do not authorize direct bank debits.
- [ ] Add private evidence upload storage for complaint photos/videos and test file access policies.
- [ ] Add a secure server-side admin provisioning process; never grant admin role from public signup.
- [ ] Test order creation, concurrent stock/price changes, permissions, error handling, and backups.
- [ ] Deploy the site and configure a domain, HTTPS, monitoring, and production environment variables.

## Important implementation notes
- The trusted create_customer_order database function calculates item prices from active database products and does not accept a browser-provided total. It currently sets delivery fee to zero; define a real delivery-fee policy before launch.
- The order function currently expects one seller per order. Mixed-seller carts must be split into separate orders or handled by a future marketplace checkout design.
- Migration 003 records a 24-hour complaint window from the database delivery timestamp and full-refund approval decisions. The SQL approval function records ledger entries; it does not call a payment gateway or transfer money.
- Seller and admin dashboard pages are role-gated in the browser and rely on Supabase RLS/RPC for actual authorization. Test all permissions in the live project before use.
- AI body measurement is not implemented. It needs a validated model/service, explicit customer consent, image privacy and retention controls, and tailor/customer verification.
- No payment provider, SMS OTP provider, delivery company, AI measurement service, or paid hosting has been connected.
- Never commit Supabase service-role keys, payment secrets, SMS credentials, or private tokens. Use server-side secrets only.
- The SQL has not been executed against a live Supabase project or professionally security-audited. Treat it as development groundwork, not production approval.