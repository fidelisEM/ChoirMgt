# Payments, contributions and cash

How money is recorded, collected, receipted and reported. The database enforces
every rule below (row level security, security-definer functions and triggers);
the screens only call it. Migrations are in `database/migrations/` and are
listed in order in `docs/TEST_CHECKLIST.md`. Run them in order; the checks in
`database/tests/payment_workflows_test.sql` run after them and roll back.

## Who can do what

| Person | Can |
| --- | --- |
| Member | See their own payments, obligations, receipts and year statement. |
| Payments manager of a choir (Treasurer, chair, admin, leader) | Record payments, create contributions, allocate, reverse, correct, issue receipts, record expenses, close days for that choir. |
| Treasurer of a wider unit (parish, decania, jimbo, taifa) | The same for the choirs and members of that unit, collecting from members or from choirs, plus the unit's own cash book. |
| Global admin | Everything. |

Wider levels are matched by place: `unit_key(choir, level)` compares the
normalised country, diocese (Jimbo), decania and parish of a choir.

## Money in

* **Payments** (`payments`): a member's payment to their choir, in its own
  currency. Never deleted; a wrong one is **reversed** with a reason, a
  slightly wrong one **corrected** with a reason. Direct edits and deletes
  through the API are blocked (migration 064).
* **Contributions** (`contributions`): monthly, special and so on, for members
  or for choirs, at choir/parish/decania/jimbo/taifa scope. A contribution asks
  each person or choir for an amount (`contribution_assignments`,
  `contribution_choir_assignments`).
* **Allocation**: a payment only counts towards a contribution when it is
  allocated (explicitly, or chosen while recording). Partial payments count at
  once; an overpayment stays unallocated and is flagged for review; a payment
  in another currency is never converted silently.
* **Choir payments** (`choir_contribution_payments`): a choir paying a wider
  unit. Kept apart from member payments and never spread over members.

## Monthly schedules

A choir's payments manager sets up a monthly schedule once (title, amount, due
day, first month). Each month's contribution is then created by itself with an
obligation for every active member (`contribution_schedules`): when a
treasurer opens Contributions, and every morning when `pg_cron` is on. A month
is never created twice, a month the treasurer already created by hand with the
same title is left alone, missed months are caught up (at most 12), and
stopping a schedule never changes contributions already made.

## Opening balances

What members already owed when the choir started can be imported from a CSV or
Excel sheet (a template with every member is offered). Rows are matched to
members by registration number, then by a name only when exactly one member has
it; anything else is listed and left out, never guessed. It is saved as one
contribution through the normal create function, due on the date given so the
arrears report ages it correctly.

## How to pay

A choir lists the ways members can pay (`payment_methods`: mobile money number
and registered name, bank account, cash). Members see them, with a copy
button, where they report a payment and on "My contributions". Entries are
switched off, never deleted.

## Writing off a debt

A treasurer who collects a contribution can forgive all or part of what a
member or a choir still owes (`waive_obligation`), with a reason. Only what is
outstanding can be written off, never what was paid. The amount due goes down,
the write-off is kept in `obligation_waivers` (who, how much, why, when), and it
can be undone with another reason. Lowering an amount due any other way through
the API is refused.

## Payment reports from members

A member can report a payment they made (amount, method, date, reference, the
contribution it is for, a picture of the message). It is only a report: the
treasurer sees it in a queue and **confirms** it (an ordinary payment is
recorded, counted towards the named contribution when the currency matches, and
the receipt is issued) or **rejects** it with a reason the member is told. A
reference that is already on a report or a payment is refused, and a member can
have at most 10 waiting (`payment_claims`).

## Checking reports against a statement

From the payment reports queue a treasurer can upload a mobile money or bank
statement (CSV or Excel). Money-in lines are paired with waiting reports by
reference. Only a pair whose reference, amount, currency (when the statement
gives one) and date (within a week) all agree is offered for confirming in one
tap; anything else is shown for the treasurer to look at, a reference that fits
more than one line or report is never paired, and lines nobody reported are
listed. Confirming uses the normal decision function, so the checks and the
audit trail are the same as confirming by hand. A statement whose columns are
not recognised is refused rather than guessed.

## Treasurer handover

A guided screen (Setup menu) shows what is still open before handing over
(reports waiting, payments to review, a cash book not closed to yesterday), who
holds the treasurer position, a backup, a one-page handover sheet, and records
that the handover happened in the audit trail. It changes nothing by itself.

## Receipts

Numbered official receipts (`payment_receipts`), A5/A4/thermal, with a QR link
`<PUBLIC_URL>/?receipt=<code>` that anyone can verify (`verify_receipt`).
Reissue and void are recorded with a reason. A reversed payment voids its
receipt. A choir's payments manager uploads the signature, stamp and the name
and title of the signatory once (`receipt_assets`); each receipt keeps the set
that was current when it was issued. The same setup holds the choir's choice of
receipt language (English or Kiswahili); whoever prints a receipt can still
switch it.

## Money out and the cash book

* **Expenses** are recorded with a category, payee, method and an optional
  receipt photo or PDF, voided with a reason, never deleted.
* **Cash book** (`cash_book`): receipts from members, payments to a wider
  unit and expenses in date order with a running balance, for one currency. An
  opening balance is set once; **closing a day** records the book balance, the
  cash counted and the difference, and locks that day.
* A **wider unit has its own book**: what it collected from choirs in, its own
  expenses out, its own opening and closings. `unit_cash_summary` also shows
  every choir's position side by side.

## Reports and statements

* **Treasurer report** (`treasurer_report`): received (members and choirs
  apart), counted vs not counted, still owed and by whom, reversals, review
  queue, by month, method and choir; Excel, CSV, PDF.
* **Treasurer dashboard card** on the home screen.
* **Arrears** (`arrears_report`): who owes, grouped by how late (not late, 1 to
  30, 31 to 90, over 90 days, counted from the oldest unpaid due date), with an
  in-app reminder per group that skips anyone told in the last 7 days.
* **Year-end statement** (`year_statement`) per member or per choir: asked,
  paid, receipted, owed on 31 December, reversals.
* Amounts are never added across currencies. Balances are always computed from
  payments and allocations, never from a stored number.

## Notifications and reminders

The database writes in-app notifications when a payment is recorded or
reversed, a receipt is issued, or someone (or a choir) is asked to pay. Daily
reminders for contributions due within 3 days or overdue need the `pg_cron`
extension; the Contributions screen shows whether they are scheduled.

## Backup

A payments manager can download a ZIP of every money record of their choir
(`choir_backup`): one CSV per table, a manifest of row counts and a README. The
export is written to the audit trail.

## Audit

Every change to contributions, allocations, payments (status), expenses and
closings is written to `contribution_audit` by triggers or by the functions;
nobody can write to it from the app.

## Large lists

Supabase gives at most 1,000 rows to one request, so any list that can grow
(a choir's payments, every member's balance on every contribution, the members
and choirs of a parish or jimbo, a contribution's allocations, the totals on the
dashboard, the board overview and the financial report) is read a page at a
time (`fetchAllRows`, 500 rows a page, in a stable order). The treasurer
report, statements, arrears, cash book and backup are computed in the database
and return a single answer, so they are not affected. The arrears screen lists
at most the 1,000 latest-paying people, while its totals count everyone.

## Known limits

* Receipts issued before a signature and stamp were uploaded stay unsigned; choir-to-unit receipts carry none.
* WhatsApp sharing sends text and a link, not the PDF file.
* Email and SMS delivery are not built.
* The backup is per choir; a wider unit's own book is not included in it.
* A choir without place details (parish, diocese, country) cannot be part of a
  wider unit's book.
