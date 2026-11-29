# TailorHub — prepaid orders, delivery promise, refunds & seller accountability

**Status:** Approved product requirements for implementation. This document is a specification, not a statement that payment, escrow, refunds, or seller deductions are already live.

## 1. Payment rule
- Cash on Delivery is not offered.
- Customers must pay the full order amount before an order is sent to a seller for production.
- An order remains `payment_pending` until the payment provider's verified server-to-server callback confirms payment.
- Never trust a browser success screen or client-supplied payment status.
- Show the full price breakdown before payment: items, customization, delivery, discounts, taxes/fees if applicable, and total.
- Do not send customer funds directly to a seller before the order's delivery and complaint window are complete, unless a compliant provider-approved settlement model requires otherwise.

## 2. Seller delivery commitment
- Each seller must provide a realistic dispatch/delivery deadline before accepting an order.
- The customer sees the promised date/time before paying.
- Seller updates order milestones: accepted, measurement/design confirmed, cutting/stitching, quality check, dispatched, delivered.
- Keep timestamped status history and notify the customer when the promised date changes.
- If the seller misses the promised delivery deadline, the customer may request a full refund immediately; the customer does not need to wait through the 24-hour post-delivery inspection period.
- Admin reviews exceptional cases such as courier delay, customer unavailable, or force majeure under a published policy. Do not silently extend the deadline.

## 3. 24-hour issue-reporting window
- The customer has **24 hours from the recorded delivery time** to report a defect or mismatch.
- The report form should capture issue category, written description, and photos/video where practical.
- Covered examples: damaged/defective stitching, wrong item/fabric/color/design, missing item, or material mismatch from the confirmed order.
- A defect that becomes apparent on the customer's first reasonable try-on is not automatically rejected just because the garment was tried on. The customer should stop using/washing/altering it after noticing the issue and submit evidence promptly.
- Ordinary wear and tear, damage caused after delivery, washing/alteration against care instructions, or a mismatch caused by measurements/design details entered and confirmed by the customer may be excluded after fair review.
- Provide accessible policy text before checkout and in the order details. Use the delivery provider's timestamp as the starting point; allow admin correction if the timestamp is demonstrably wrong.

## 4. Full-refund decision
- If an eligible seller-caused defect/mismatch is verified, refund **100% of the amount paid by the customer for that affected order**, including delivery charges collected for that order.
- If the promised delivery deadline is missed and the order is cancelled under this policy, refund 100% of the amount paid.
- If only one item in a multi-item order is affected, the policy must state whether refund is for that item or the whole order; default recommendation is affected item plus its attributable delivery charge, unless the issue makes the whole order unusable.
- Refund request status: submitted, under_review, evidence_requested, approved, rejected_with_reason, refund_processing, refunded.
- Tell the customer the decision and reason. Refund timing depends on the payment provider and bank; show an estimate only after provider confirmation.
- Do not promise instant refunds if the provider cannot support them.

## 5. Seller responsibility and penalty ledger
- Record seller-caused refund amount, platform commission reversal, any separately defined penalty, evidence, decision, and appeal outcome in an immutable/auditable seller ledger.
- First recover/offset from the seller's unsettled payable balance only where the seller agreement and payment-provider settlement arrangement expressly permit it.
- If unsettled funds are insufficient, create a seller debt/claim and suspend new orders or payouts according to the seller agreement and a fair appeal process.
- **Do not automatically debit a seller's bank account.** Direct bank debit requires a supported mandate, explicit consent, provider/bank capability, and legal review.
- Set penalty amounts/rules transparently before seller onboarding. Avoid an undefined or arbitrary fine. A full customer refund and an additional seller penalty are separate ledger entries; never charge the seller twice for the same refund principal.
- Give sellers a dispute/appeal workflow and retain admin decision logs.

## 6. Payout hold and payment-provider requirements
- Preferred flow: customer pays an approved payment provider; funds are held/settled under a provider-approved marketplace or escrow arrangement; seller payout occurs after delivery and the complaint window, subject to open claims.
- Do not describe an ordinary merchant gateway account as escrow unless the provider contract and applicable Bangladesh rules actually support escrow/marketplace split settlement.
- Before implementation, obtain written confirmation from the selected provider about: marketplace onboarding, personal vs business account eligibility, settlement bank-account requirements, delayed seller payouts/holding funds, split settlements, full/partial refunds, refund fees, chargebacks, and API/webhook support.
- If no compliant hold/escrow feature is available, do not simulate custody of seller/customer funds in the app. Use a provider-approved alternative and disclose it clearly.

## 7. Admin controls
- Configure seller delivery promises, refund categories, complaint deadline (default 24 hours), evidence requirements, delivery areas/fees, commission, penalty schedule, and escalation rules.
- Admin can review evidence, approve/reject with reason, trigger provider refund, pause seller listings, hold eligible seller payouts, and resolve appeals.
- Every sensitive action must be role-protected and audit-logged. No admin action should rewrite payment-provider truth.

## 8. Required customer/seller protections
- Show seller identity, product/customization details, measurements, delivery promise, total price, and refund terms before payment.
- Require the customer to confirm measurements/design details before production.
- Provide customer notifications for payment confirmation, seller acceptance, progress, dispatch, delivery, complaint deadline, refund decision, and refund completion.
- Provide seller notifications for new paid orders, deadlines, complaints, evidence requests, refund decisions, and appeals.
- Prevent a seller from editing confirmed customer measurements/design choices without customer approval.
- Keep personal measurements and body images private, access-controlled, and retained only as long as needed.

## 9. Acceptance tests before launch
- Unpaid order cannot enter production.
- Fake browser payment success cannot mark an order paid.
- Seller cannot change the promised delivery date without a recorded reason and customer notification.
- Missed deadline exposes a full-refund request path without a 24-hour wait.
- Defect report is accepted only within 24 hours of verified delivery, with an admin correction path for incorrect timestamps.
- Approved eligible claim refunds the correct full amount through the provider and records the result.
- Seller refund/penalty ledger is auditable; no unsupported direct bank debit is attempted.
- Seller cannot access another seller's orders or customer private measurements.
- Customer and seller can see the current complaint/refund status.
