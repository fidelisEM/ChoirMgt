# Launch checks

Do steps 1 to 3 on the **development** (test) project, with **test accounts
only**. Check that no real choir members use it. Deleting an account cannot be
undone.

## 1. Check migrations 075 and 076

In the Supabase **SQL Editor**. It only reads. All five should be `true`.

- [x] Done on 1 December 2026: all `true`.

```sql
select
  to_regprocedure('public.anonymize_account(uuid)') is not null
    as deletion_function_075,
  exists (
    select 1 from pg_trigger where tgname = 'choirs_refuse_deleted_owner'
  ) as deletion_guard_075,
  coalesce(
    pg_get_functiondef(to_regprocedure('public.anonymize_account(uuid)'))
      like '%sender_name%', false
  ) as latest_075,
  exists (
    select 1 from information_schema.columns
    where table_schema = 'public'
      and table_name = 'attendance_records'
      and column_name = 'absence_reason'
  ) as excused_column_076,
  exists (
    select 1 from pg_constraint
    where conname = 'attendance_records_reason_check'
  ) as excused_rule_076;
```

## 2. Account deletion

### Deploy the function (in a terminal, from the project folder)

Sign in to Supabase, once:

```bash
supabase login
```

Deploy to the **development** project. The command reads that project's ID from
`env/development.json`, so there is nothing to type in:

```bash
supabase functions deploy delete-account --project-ref "$(python3 -c "import json;print(json.load(open('env/development.json'))['SUPABASE_URL'].split('//')[1].split('.')[0])")"
```

### Test it

Start the app with the development settings. Register new accounts with test
email addresses.

- [ ] **Only Admin is refused.** Make a test choir with one Admin. As that
      Admin, delete the account. It should say to appoint another Admin first,
      and the account should still work.
- [ ] **Only Super Admin is refused.** Only if the test project has exactly one
      Super Admin, and it is a test account.
- [ ] **A normal member can be deleted.** First, as a new test member, add a
      phone number and send a request to register a choir (leave it waiting).
      Then delete the account. Signing in with it again should fail.
- [ ] **Their details are gone.** Run the query below.
- [ ] **Choirs still work.** Create a choir and edit one.

To open delete: profile, edit profile, delete account.

After deleting, in the SQL Editor:

```sql
select u.full_name, u.email, u.phone_number, u.is_active, u.deleted_at,
       r.status as choir_request, r.contact_phone, r.message
from public.users u
left join public.choir_registration_requests r on r.requested_by = u.id
where u.deleted_at is not null
order by u.deleted_at desc
limit 5;
```

Expected: name `Deleted user`, an email ending `@deleted.invalid`, an empty
phone, `is_active` false, the choir request `cancelled`, and an empty contact
phone and message.

## 3. Password reset

In the Supabase dashboard: **Authentication > Emails > Reset Password**. Add
this line to the email and save:

```html
<p>Your code is: {{ .Token }}</p>
```

- [ ] In the app, tap **Forgot password** and enter a test account's email.
- [ ] The email arrives with a code.
- [ ] A wrong code is refused.
- [ ] The right code and a new password work.
- [ ] You can sign in with the new password, and not with the old one.
- [ ] In Settings, **Change password** refuses a wrong current password, and
      works with the right one.

Supabase's built-in email sending is only for testing and is tightly limited.
Set up your own email service (SMTP) before launch.

## 4. App checks

On a computer and a phone, in English and Kiswahili:

- [ ] Sign up and ask to join a choir; an Admin approves it.
- [ ] Attendance: mark Present, Late, Absent and Excused (with a reason and with
      "Other"); reload and check; change Excused to Present.
- [ ] Attendance reports and PDF and Excel exports show Excused.
- [ ] Payments and receipts.
- [ ] Sign in as each role. Each sees only what it should, including absence
      reasons.

## 5. Before merging into `main`

- [ ] `web/privacy.html` reviewed, legal duties checked, date filled in and the
      draft note removed.
- [ ] GitHub secrets set: `SUPABASE_URL_PROD`, `SUPABASE_ANON_KEY_PROD`,
      `FIREBASE_PROJECT_ID` (`choir-mgmt-prod`), `FIREBASE_SERVICE_ACCOUNT`.
- [ ] Live database backed up, then every missing migration run (see
      `docs/TEST_CHECKLIST.md`). Run `076` before the new app goes live.
- [ ] `delete-account` deployed to the **production** project.
- [ ] Reset Password email and SMTP set up on the production project.
- [ ] Pull request #5 checks pass.

Merging into `main` can publish to https://choirs-management.web.app.

Not working yet, left for later: the **Theme** option and the **notification
switches** in Settings.
