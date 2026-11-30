## Summary

Join requests, choir management, and a complete payments system for the choir
management app.

* **Join requests and choirs**: requests to join a choir, choir registration
  requests with admin approval, choir codes and member ids, account roles,
  in-app notifications, messaging.
* **Contributions and treasurers**: contributions for members or choirs at
  choir/parish/decania/jimbo/taifa level, multi-level Treasurer access, explicit
  allocation of payments, overpayments kept and flagged, duplicate protection.
* **Receipts**: numbered official receipts with a QR link anyone can verify,
  A5/A4/thermal, print and share, reissue and void with a reason, with the choir's signature and stamp.
* **Reports**: treasurer report and dashboard card, year-end statements per
  member and per choir, member self-service ("My contributions"), Excel/CSV/PDF.
* **Member payment reports**: members report a payment, the treasurer confirms or rejects it.
* **Monthly schedules**: monthly contributions that create themselves.
* **Opening balances**: import what members already owed from a spreadsheet.
* **How to pay, statement checking, handover**: members see the choir's payment details; a treasurer can match reports to a statement and hand over cleanly; receipts can be in English or Kiswahili.
* **Write-offs and choir reports**: debts can be forgiven with a reason (and undone); choirs report their payments to a unit.
* **Backup**: a ZIP of a choir's money records for safekeeping or handover.
* **Cash**: expenses with receipt files, cash book with daily closing for a
  choir and for a wider unit.
* **Controls**: money records change only through audited workflows (reverse,
  correct, void, reallocate); direct edits and deletes through the API are
  blocked; every change is in the audit trail.

See `docs/PAYMENTS.md` for the rules and the database design.

## Database

Migrations 037 to 072 in `database/migrations/` (listed in order in
`docs/TEST_CHECKLIST.md`). They must be run in order against Supabase before
the app is deployed. `database/tests/payment_workflows_test.sql` checks the
workflows and rolls everything back; it finds a global admin by itself.

## Test plan

- [ ] Run migrations 045 to 072 in order; none errors
- [ ] Run `database/tests/payment_workflows_test.sql`; it prints
      `ALL ... CHECKS PASSED` for each section
- [ ] Record a payment, allocate it, issue a receipt, scan its QR code
- [ ] Reverse a payment; its receipt is void and the balance returns
- [ ] Record an expense, close a day, try to add an expense to that day
- [ ] As a member: My contributions, a receipt, the year statement
- [ ] As a parish Treasurer: collect from choirs, unit cash book
- [ ] Set `PUBLIC_URL` and scan a receipt on a phone
- [ ] CI: `flutter analyze --fatal-warnings --no-fatal-infos` and `flutter test`

## Not included

Email and SMS delivery, sending the
receipt as a file over WhatsApp.
