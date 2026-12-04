# Short notes: Choir Management System

Written on 3 December 2026.

## What it is

A Flutter app for church choirs. It runs as a website and an Android app.
Supabase provides the database and sign-in. The website is hosted on Firebase.

## Main features

- **Members and roles:** people can join choirs and Admins approve them. Members
  can have several roles. There are account roles (Super Admin and others),
  choir roles and Treasurer scopes.
- **Attendance:** Present, Late, Absent and Excused, with a reason for excused
  absences. It has reports and PDF or Excel exports.
- **Payments and contributions:** monthly and special contributions, receipts
  with QR verification, payment reports, a cash book, write-offs and treasurer
  handover.
- **Choir life:** events, prayer and welfare requests, committee projects, board
  records, a member directory, a gallery, certificates and music.
- **Reports and member view:** Overview, Membership, Attendance and Financial
  reports. Members can see their own attendance and contributions.
- **Account tools:** password reset by emailed code, change password, account
  deletion and Settings.

## Where things live

| What | Where |
|---|---|
| App code | `lib/` |
| Database changes | `database/migrations/` (numbered; latest are `075` account deletion and `076` Excused) |
| Server function | `supabase/functions/delete-account/` |
| Privacy policy page | `web/privacy.html` |
| Deployment rules | `.github/workflows/` |
| Guides | `docs/TEST_CHECKLIST.md`, `docs/LAUNCH_CHECKS.md`, `docs/ANDROID_RELEASE.md` |

## Addresses

- Planned website: https://choirs-management.web.app (Firebase project
  `choir-mgmt-prod`).
- Old site: https://choir-mgmt-prod.web.app. It was published before the work
  in this branch and has not been replaced.
- Contact for privacy and support: innovatefidelis@gmail.com

## State on 3 December 2026

- Work is on branch `feature/join-requests`. Pull request #5 targets `main` and
  is a draft. GitHub checks passed on it.
- Account deletion and password reset are built. Only the first deletion test
  (the only Admin is refused) has passed.

## Known limits

- The **Theme** choice in Settings does not work yet.
- The **notification switches** in Settings do not work yet.
- The Google and Apple sign-in buttons are hidden.
- Android release builds need signing secrets in GitHub.
- The privacy policy is a draft. It needs a review and a date.

## Before merging into `main`

Finish the checks in `docs/LAUNCH_CHECKS.md`. Merging into `main` can publish
the website.
