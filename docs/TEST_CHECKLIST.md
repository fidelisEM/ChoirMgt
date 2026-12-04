# Choir Management System: test checklist

Work top to bottom. Tick a box only when you **saw** the expected result.
If something fails, stop on that line and send me the line number, what you
did and what happened (see "Reporting a problem" at the end).

---

## 0. Before you start

### 0.1 Run the migrations

In the Supabase dashboard open **SQL Editor** and run these files from
`database/migrations/`, **in this order**. Skip any you have already run.

| Order | File | What it adds |
|---|---|---|
| 1 | `012_super_admin_inherits_admin_privileges.sql` | global admin helper |
| 2 | `018_choir_join_requests.sql` | join requests |
| 3 | `020_users_available_to_add.sql` | "add member" list |
| 4 | `021_global_admins_update_choirs.sql` | admins can edit any choir |
| 5 | `022_choir_role_permissions.sql` | role permissions |
| 6 | `023_member_requests.sql` | member requests |
| 7 | `024_member_request_threads.sql` | request replies |
| 8 | `025_events_and_calendar.sql` | events and calendar |
| 9 | `026_member_support_cases.sql` | prayer, welfare, feedback |
| 10 | `027_committee_projects.sql` | projects |
| 11 | `028_board_governance.sql` | board records |
| 12 | `029_choir_community.sql` | directory, gallery, certificates |
| 13 | `030_certificate_verification.sql` | certificate verification |
| 14 | `031_repertoire_and_programmes.sql` | repertoire and programmes |
| 15 | `032_song_rhythm.sql` | song rhythm |
| 16 | `033_song_codes_and_archive.sql` | song codes and archive |
| 17 | `034_programme_types_and_item_details.sql` | programme types and item details |
| 18 | `035_programme_part_songs.sql` | programme part songs |
| 19 | `036_event_songs.sql` | event songs |
| 20 | `037_notifications.sql` | notifications |
| 21 | `038_delete_attendance_session.sql` | delete attendance session |
| 22 | `039_choir_acronym_and_member_ids.sql` | choir acronym and member ids |
| 23 | `040_account_roles.sql` | account roles |
| 24 | `041_choir_registration_requests.sql` | choir registration requests |
| 25 | `042_choir_member_count.sql` | choir member count |
| 26 | `043_known_parishes.sql` | known parishes |
| 27 | `044_send_choir_message.sql` | send choir message |
| 28 | `045_contributions.sql` | contributions, allocations, audit trail |
| 29 | `046_treasurer_scopes.sql` | parish, decania, jimbo, taifa treasurers; collecting from choirs |
| 30 | `047_looser_unit_matching.sql` | match places ignoring case, spaces, punctuation |
| 31 | `048_scope_excluded_choirs.sql` | admin list of choirs left out of a unit |
| 32 | `049_backfill_choir_leaders_as_members.sql` | add each choir's admin and leader as members |
| 33 | `050_registration_request_decania.sql` | decania on choir registration requests |
| 34 | `051_contribution_reminders.sql` | send reminders to those who still owe |
| 35 | `052_admin_demotion_and_cross_choir_payments.sql` | last-admin guard, demotion, payment member check |
| 36 | `053_payment_amount_size.sql` | larger payment amounts |
| 37 | `054_gap_fixes.sql` | one-step member edit, audited place names, daily reminders |
| 38 | `055_payment_workflows.sql` | overpayments kept, explicit currency allocation, no duplicate payments, audited reversals |
| 39 | `056_official_receipts.sql` | numbered official receipts, public check, reissue and void |
| 40 | `057_treasurer_report.sql` | the treasurer's financial report |
| 41 | `058_expenses_and_cash_book.sql` | expenses, the cash book and daily closing |
| 42 | `059_payment_notifications.sql` | notifications for payments, receipts and contributions |
| 43 | `060_unit_cash_summary.sql` | cash position of a parish, decania, jimbo or taifa |
| 44 | `061_unit_expenses_and_ledger.sql` | expenses and a cash book for a parish, decania, jimbo or taifa |
| 45 | `062_reminder_status.sql` | shows whether daily payment reminders are scheduled |
| 46 | `063_year_statement.sql` | year-end statement per member and per choir |
| 47 | `064_protect_records.sql` | money records can only change through audited workflows |
| 48 | `065_receipt_signature_stamp.sql` | signature and stamp on official receipts |
| 49 | `066_arrears.sql` | arrears report by how late, with reminders per group |
| 50 | `067_choir_backup.sql` | download a complete copy of a choir's money records |
| 51 | `068_payment_claims.sql` | members report payments; the treasurer confirms or rejects |
| 52 | `069_contribution_schedules.sql` | monthly contributions that create themselves |
| 53 | `070_fix_file_storage_rules.sql` | fixes who can add and read payment proof and expense receipt files |
| 54 | `071_payment_info_handover_receipt_language.sql` | how to pay shown to members, treasurer handover, receipt language |
| 55 | `072_writeoffs_and_choir_claims.sql` | write off a debt with a reason; choirs report payments to a unit |
| 56 | `073_music_favorites.sql` | favourite songs belong to each person |
| 57 | `074_music_owner_edit.sql` | the person who added a public song can fix it (not delete it) |
| 58 | `075_delete_own_account.sql` | delete my account; afterwards run `supabase functions deploy delete-account` |
| 59 | `076_excused_absence.sql` | excused absence with a reason. Run it **before** deploying this version, or attendance cannot be saved |
| 60 | `077_join_requests_and_choir_creation.sql` | answering join requests (approve, reject, cancel), no self-approval, no duplicate members, choirs only added by an Admin. Run it **before** deploying this version, then `database/tests/077_join_requests_and_choir_creation_test.sql` on a test project |

`019` is **not** on the list: it stops ordinary users creating choirs. Decide
that separately.

Each file should end with **Success**. If one gives an error, stop and send
me the error text.

### 0.2 Check that everything is in place

Run this. Every number should be **1 or more**:

```sql
select
  (select count(*) from pg_proc where proname = 'users_available_to_add') as m020,
  (select count(*) from pg_policies where policyname = 'Global admins can update choirs') as m021,
  (select count(*) from pg_proc where proname = 'choir_can' and prosrc like '%vote_resolutions%') as m022_to_028_roles,
  (select count(*) from information_schema.tables where table_name = 'member_requests') as m023,
  (select count(*) from information_schema.tables where table_name = 'member_request_messages') as m024,
  (select count(*) from information_schema.tables where table_name = 'events') as m025,
  (select count(*) from information_schema.columns where table_name = 'member_requests' and column_name = 'subtype') as m026,
  (select count(*) from information_schema.tables where table_name = 'projects') as m027,
  (select count(*) from information_schema.tables where table_name = 'board_meetings') as m028,
  (select count(*) from information_schema.tables where table_name = 'gallery_items') as m029;
```

- [ ] All ten numbers are 1 or more

### 0.3 Start the app

- [ ] From `/home/fidelism/Desktop/choirmgt-joinreq` the app opens at `http://localhost:5000`
- [ ] You can sign in as the super admin

---

## 1. Set up test people

You need these accounts. Use real or test emails; one person can be several.

| Role to test | How to give it |
|---|---|
| **Super admin** | the account you already use |
| **Choir admin** | Edit member, Member role = **Choir Admin** (super admin only) |
| **Chairperson** | Role **Leader**, position **Chairperson** |
| **Secretary** | Role **Leader**, position **Secretary** |
| **Treasurer** | Role **Leader**, position **Treasurer** |
| **Music Director** | Role **Leader**, position **Music Director** |
| **Committee member** | Role **Committee** |
| **Board member** | Role **Board** |
| **Patron** | Role **Patron** |
| **Ordinary members (2 or 3)** | Role **Choir member**, no position |

How: sign in as super admin, open the choir, **Members**, the member, **Edit**.

- [ ] Each role above is set and saved
- [ ] After saving, the member's page shows the roles (for example "Leader, Choir Admin")
- [ ] Each person set a password you know, and you can sign in as them
- [ ] At least two ordinary members belong to the same choir
- [ ] At least one person in another choir, or in no choir, for the negative tests

---

## 2. Sign-up and joining (phase 0)

Use a brand-new email.

- [ ] Register with a **real full name** and pick a choir
- [ ] Sign in: the dashboard shows **your name**, not "User"
- [ ] The dashboard says your request is waiting
- [ ] Sign in as the choir admin: **People waiting to join** shows the request, with the name
- [ ] Open it: name, email, phone and message look right
- [ ] **Approve**: the person becomes a member with a registration number
- [ ] Sign in as the new member: the request now reads Approved, and the dashboard shows their choir
- [ ] Register another account and **Reject** it: the person sees Rejected
- [ ] **Find a choir** page: request to join a second choir; Cancel it before approval

### Add member list

- [ ] **Add member** lists only people who are in **no choir** and have **no waiting request**
- [ ] Typing in the search box only narrows that list
- [ ] Someone already in a choir does **not** appear

---

## 3. What each role can see and do

For each person, sign in and check the menu and the buttons.

| Role | Should see | Should **not** see |
|---|---|---|
| **Ordinary member** | Dashboard, Music, My Attendance, My Contributions, Announcements, Events, Projects, Community | Choirs, Members, Reports, Governance |
| **Treasurer** | Payments (full), Reports | Add member, Governance |
| **Secretary / Chairperson** | Choirs, Members, Reports, join requests, Events (create) | Record payment |
| **Music Director** | join requests, attendance, can create **rehearsals only** | Members, payments, other event types |
| **Patron** | join requests, Reports | Add member, attendance |
| **Committee** | Projects (create), can create events | Governance, join requests |
| **Board** | Governance, Reports, all projects with budgets | Add member, record payment, edit projects |
| **Choir admin** | everything in the choir | nothing hidden |

- [ ] Ordinary member: menu matches the table
- [ ] Treasurer: can record a payment; cannot open Add member
- [ ] Secretary: can approve a join request and add a member; cannot record a payment
- [ ] Music Director: can approve a join request; in the event form only **Rehearsal** is offered
- [ ] Patron: can approve a join request
- [ ] Committee: can create a project; **no** Governance tab
- [ ] Board: has the Governance tab; the Projects page shows budgets but has no add or edit
- [ ] Only the super admin, an admin or the choir admin sees **Choir Admin** in a member's role list
- [ ] A Secretary cannot change a member's role (the role field is locked)

---

## 4. The member portal

Sign in as an ordinary member who has payments and attendance recorded.

- [ ] Dashboard shows **My choir life**: attendance rate, total paid, outstanding
- [ ] It shows **no** choir-wide totals
- [ ] **My Attendance**: rate, present, late, absent, and a list of events
- [ ] **My Contributions**: total paid, outstanding balance, history, "by type"
- [ ] **Download statement** gives a PDF with the right name and payments
- [ ] **My membership** card: choir, registration number, voice part, status, roles
- [ ] **Announcements** lists announcements; discussions between leaders are not shown
- [ ] As another ordinary member: you cannot see the first member's payments anywhere

### Voice part

- [ ] As a Secretary, edit a member and set **Voice part = Tenor**
- [ ] The member sees Tenor on their membership card

---

## 5. Requests and support

### Corrections

- [ ] On My Contributions tap the flag on a payment, write a message, send
- [ ] On My Attendance do the same for a record
- [ ] On the membership card tap **Request a correction**
- [ ] The **Treasurer** sees the payment request; the **Secretary** sees the profile request
- [ ] The Treasurer does **not** see the profile request

### Prayer, welfare, feedback

As an ordinary member open **My requests**, then **+**:

- [ ] **Prayer intention**: choose a kind, mark **urgent**, send
- [ ] **Welfare**: choose a kind, send
- [ ] **Feedback**: switch on **Send without my name**, send
- [ ] All three appear in My requests with status **Pending**

As a Secretary:

- [ ] **Requests waiting** card shows the count and a red **urgent** count
- [ ] Urgent comes first in the list
- [ ] The filters (Urgent, Prayer, Welfare, Feedback, Corrections) work
- [ ] The anonymous feedback shows **Anonymous member**, no name
- [ ] **Take this case** sets Under review
- [ ] Add a **private note**; the member can **not** see it
- [ ] Reply to the request; status becomes **Responded**

As the ordinary member:

- [ ] A red **New answer** badge appears on the dashboard and on the request
- [ ] Opening it shows the reply with its date; the badge goes away
- [ ] Send a **follow-up**; status goes back to Pending
- [ ] Secretary presses **Resolve**: the member sees **Resolved** and cannot reply

### Privacy

- [ ] The **Treasurer** does **not** see welfare or prayer requests
- [ ] A different ordinary member sees none of them

---

## 6. Events and calendar

As a Secretary or Chairperson:

- [ ] **Events**, then **+**: create a **Retreat** with a date, venue, **registration required**, **limit 2**, a **deadline** in the future
- [ ] It appears in Agenda, Month (with a dot) and Week views
- [ ] Create a **Rehearsal**: registration starts **off**
- [ ] Create a **weekly repeat** (4 weeks): four events appear
- [ ] The dashboard **Upcoming events** card lists the next ones

As three different ordinary members, open the retreat and press **Going**:

- [ ] First two: "Going"; the page says **0 spaces left** after the second
- [ ] Third: **On the waiting list**
- [ ] The second member changes to **Not going**: the third member now shows **Going** (refresh)
- [ ] Press **Maybe**: it does not use a place
- [ ] As the Secretary, **raise the limit**: any waiting person moves up

Deadline and cancel:

- [ ] Edit the retreat so the deadline is in the past: an ordinary member sees **Registration is closed**
- [ ] The Secretary can still change responses after the deadline
- [ ] **Cancel event** with a reason: members see **Cancelled** and the reason, and cannot respond

Attendance:

- [ ] Event menu, **Create attendance session**: the normal attendance screen opens
- [ ] Mark one "Going" person **Absent** and one non-RSVP person **Present**
- [ ] **Event report** shows: registered, waiting, maybe, not going, no response
- [ ] The report lists the absent "Going" person under **Said going but did not attend**
- [ ] It lists the other person under **Attended without registering**
- [ ] Changing an RSVP afterwards does **not** change the attendance record

Music Director:

- [ ] Can create and edit a rehearsal; cannot edit the retreat

Categories:

- [ ] As the choir admin, **Manage categories**: add "Outreach"
- [ ] It is offered in the event form

---

## 7. Projects

As a Committee member or Secretary:

- [ ] **Projects**, **+**: create a project with objective, expected results, responsible person, budget 500,000, dates
- [ ] Add 4 **tasks**, assign one to an ordinary member
- [ ] Tick 2 tasks: progress shows **50%**
- [ ] Record an expense of 200,000: spent, remaining and the bar are right
- [ ] Record expenses over the budget: it says **Over budget by**
- [ ] A project past its end date shows **Late** in red
- [ ] Set it **Completed** and write the **final report**; progress shows 100%

As the assigned ordinary member:

- [ ] You can tick **your** task, and no one else's
- [ ] You can see the project but **no budget, no expenses, no final report**
- [ ] **I want to help** adds you as a volunteer; the Secretary sees you listed
- [ ] A project not marked public is **not** in your list

As the Board member / Treasurer:

- [ ] You see budget and spending but cannot add, edit or tick anything
- [ ] The dashboard **Projects overview** counts active, completed, late, overdue tasks

---

## 8. Governance (board)

As a Board member:

- [ ] **Governance** tab: Overview, Meetings, Resolutions, Objectives, Risks
- [ ] **Meetings**: add a board meeting with agenda and minutes; it shows **Draft**
- [ ] Tick **minutes approved**: it shows **Approved**
- [ ] **Resolutions**: create one; status Proposed; link it to the meeting
- [ ] **Vote** Approve; the tally updates
- [ ] A second Board member votes Reject; you can change your own vote
- [ ] Set the resolution **Approved** with a responsible person and a past deadline: it shows **overdue**
- [ ] **Objectives**: add one with progress 40; the Overview shows the average
- [ ] **Risks**: add one with likelihood High and impact High: it shows **High**, first in the list
- [ ] Overview shows collected this year and active members as **totals only**

Privacy:

- [ ] Choir admin, Chairperson and Secretary can open Governance
- [ ] Only **Board members and the choir admin** can vote
- [ ] **Committee, Treasurer, Patron and ordinary members have no Governance tab**
- [ ] As an ordinary member, the board minutes cannot be reached any other way

---

## 9. Community

Directory:

- [ ] **Community**, **Directory**: members listed with photo, name, voice part
- [ ] Search and the voice-part filters work
- [ ] No email or phone appears anywhere
- [ ] A member turns off **Show me in the choir directory**; they disappear from the list

Gallery:

- [ ] An ordinary member **adds a photo**: it shows under "Your submissions waiting for approval"
- [ ] Another ordinary member does **not** see it yet
- [ ] A Secretary or Committee member sees it under **Waiting for approval** and **Approves** it
- [ ] Now everyone in the choir sees it, in its album; tapping opens it full size
- [ ] A Secretary's own upload is approved straight away
- [ ] **Add a video** with a YouTube link: tapping opens it
- [ ] A photo over 8 MB is refused with a message
- [ ] A person in **another choir** cannot see this gallery

Certificates:

- [ ] As a Secretary, **Issue a certificate** to a member
- [ ] The member sees it in **My certificates**; **Download** gives a PDF with their name, title, number and date
- [ ] Two certificates have different numbers
- [ ] The Secretary can **withdraw** one; it disappears for the member
- [ ] A member cannot see another member's certificates

---

## 10. Privacy: things that must **not** work

Sign in as an ordinary member and confirm each is refused or invisible.

- [ ] Another member's payments or attendance
- [ ] The Members, Reports, Choirs or Governance tabs
- [ ] Project budgets and expenses
- [ ] Anyone else's requests, replies or notes
- [ ] Event responses of other members (only the totals)
- [ ] A cancelled or draft event's responses
- [ ] Board meetings, resolutions, risks
- [ ] Certificates of other people
- [ ] Gallery photos waiting for approval that someone else sent

---

## 11. Screen sizes and language

- [ ] Resize the browser to phone width: pages fit, nothing overflows, the menu is usable
- [ ] On a very wide window the content stays in a centred column
- [ ] The bottom menu on a phone is not unreadable for a leader (known: it is crowded)
- [ ] Switch to **Swahili**: the new screens show Swahili, not keys like `evGoing`
- [ ] No red error screen appears anywhere you clicked

---

## Reporting a problem

Send me:

1. The **line** of this checklist (or the section number).
2. **Who** you were signed in as (the role, not the password).
3. **What you did** and **what you saw** instead.
4. Any **red text** on the screen, or the first lines from the browser console
   (right-click, Inspect, Console).
5. If it looks like a database error, the **error text** from Supabase.

Tests that touch money, board records and privacy matter most. If you only have
time for part of this list, do sections **0, 3, 5, 6 and 10**.

| 61 | Run migration `078`, then `database/tests/078_member_directory_and_audit_test.sql` on a TEST project. Then in the app, Members: search by name and member ID, filter by status and voice part, sort, change pages, change one member's status (a reason is asked), change two members at once, export PDF/Excel/CSV, and sign in as an ordinary member and as another choir's admin: both must be refused. | |
| 62 | Run migration `079`, then `database/tests/079_attendance_summary_and_audit_test.sql` on a TEST project. Then in the app, Attendance: change the period (today, week, month, last month, year, custom) and check the cards; search and filter the history; open a session; correct a mark (Absent to Excused) and check the correction is in `attendance_audit`; open the Reports section; export PDF/Excel/CSV and compare with the screen. Sign in as an ordinary member and as another choir's admin: both must be refused. | |
| 63 | Run migration `080`, then `database/tests/080_events_directory_and_history_test.sql` on a TEST project. Then in the app, Events: check the five cards against the list; tap each card; search; filter by category, dates, venue, organizer; sort; page; switch List/Month/Week/Day and move between dates; create an event (try an end before the start, and a deadline after the start); edit its time (members should get a notification); cancel it with a reason; check the History section; try to delete a past event (must be refused); start attendance from an event twice (one session only); export PDF/Excel/CSV. Sign in as an ordinary member and as another choir's admin: members see no drafts, outsiders are refused. | |
| 64 | Run migration `081`, then `database/tests/081_project_workflow_and_finance_test.sql` on a TEST project. Then in the app, Projects: create a project (it must be a draft; currency is required); submit it; as a different approver take it for review, reject it with a reason, resubmit and approve; check you cannot approve your own proposal; start it; add tasks and milestones; record funds and an expense (same reference twice must be refused); void one with a reason; try to complete it with open work (must be refused), then finish it with a report; check the History section, per-currency money on the list, filters, search, paging and PDF/Excel/CSV export. Sign in as an ordinary member (no money anywhere) and as another choir's admin (refused). | |
| 65 | Run migration `082`, then `database/tests/082_governance_board_terms_and_records_test.sql` on a TEST project. Then in the app, Governance: as a choir admin set up the standard positions; add board members from existing members (a full position and a repeat must be refused); check the composition numbers; end one with a reason and find them under Former and in History; make a committee and put one person on two; make a meeting, invite, mark attendance, add minutes, cancel one with a reason; record a decision through the new statuses; upload a document for governance only and one for members, open both as a member (only the second opens); record an election with nominations; export the reports. Sign in as an ordinary member and as another choir's admin: no governance access. Switch choir and check every tab reloads. | |
| 66 | Run migration `083`, then `database/tests/083_community_feed_test.sql` on a TEST project. Create the `community-media` bucket check: Storage should list it as private. Then in the app, Community: post text, a picture and a PDF; react (change and remove it); comment, reply, edit and withdraw; report a post as another member and resolve it as a moderator (hide, restore, dismiss, restrict); publish, pin, edit and archive an announcement as a leader (members get a notification, an ordinary member cannot publish); post a prayer request and check it starts as welfare leaders only, then check a second member cannot see it; make a group and check a non-member cannot read it; turn recognition off and check a leader cannot name you. Try opening a media link after the post is hidden or the link expires. Check an ordinary member sees no Moderation or Activity tab. Switch choir and check every tab reloads. | |
| 67 | Run migration `084`, then `database/tests/084_messages_hardening_test.sql` on a TEST project. Then in the app, Messages: send a message to chosen people (only they are notified and can open it), send an announcement as a leader (the others get a notification), start a discussion (nobody is notified), reply (the writer is notified). Sign in as an ordinary member: the compose screen offers only Discussion. Open a long board and check it loads quickly. Check a message turns read only after you open it. | |
| 68 | Run migration `085`, then `database/tests/085_music_archive_history_test.sql` on a TEST project. Then in the app, Music > Our List: archive one song and several (a reason is required; nothing is archived without one), restore one, open its History (who, when, why). Archive a programme with a reason and check it leaves the list. Edit a programme's parts, save, and check they are kept; try saving with the network off and check the old parts are still there. Sign in as an ordinary member: no archive or history buttons. | |
| 69 | Run migration `086`, then `database/tests/086_profile_self_edit_guard_test.sql` on a TEST project. Then in the app, Settings > Edit profile: change only the name and save (no email is sent). Change the email and save: you are told to check the new inbox, the profile still shows the old email, and after you confirm from the inbox the profile shows the new one. Try saving the same email in a different case: nothing is sent. | |
| 70 | Run migration `087`, then `database/tests/087_notification_preferences_test.sql` on a TEST project. Then in the app, Settings > Notifications: switch Events off, have an admin change an event, and check you get no notification but another member does; switch Payments off and record a payment for yourself; check join/role notices still arrive. Switch it back on and check they return. Check the switches look the same on a second device. | |
| 71 | Run migration `088`, then `database/tests/088_choir_settings_test.sql` on a TEST project. Then in the app, Choir Settings as admin: set Reminders (events on, 24 hours; contributions on, 3 days) and Save; set the grace period to 30 and check a new attendance session starts at 30. Edit one message template, open Messages > New and use the template button to fill the message; reset it to the built-in wording. Create an event for tomorrow and check members get a reminder within the hour (needs pg_cron). Sign in as an ordinary member: the settings are readable but nothing can be changed or saved. | |
| 72 | Run migration `089`, then `database/tests/089_choir_join_policy_test.sql` on a TEST project. Then in the app, Choir Settings > Privacy as admin: switch Public off and Save, then search for the choir as someone with no tie to it (it must not appear) and as a member (it must). Switch self-registration off and check a request is refused and the choir shows as not taking requests. Switch it on with approval off and check a new request joins the person straight away with a member number. Change the location and Save, and check it shows after reopening Choir Settings. | |
| 73 | Dark mode (needs no migration). In Settings > Theme choose Dark: the whole app should turn dark at once with nothing left white, and nothing reset (open a form, type in it, switch the theme, and check the text is still there). Choose Light and System (with the device in dark, then light). Close and reopen the app: the choice is kept. Then walk every screen once in dark and note any white panel, unreadable text, or washed-out colour: Dashboard, Members, Attendance, Events, Projects, Governance, Community, Payments, Reports, Music, Messages, Settings, Choir Settings, and the PDFs/exports (these stay as they are). Report the screen and what looks wrong. | |
