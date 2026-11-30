# Choir Management System

A fully-featured Flutter application for comprehensive choir management including member registration, attendance tracking, QR code scanning, payment processing, automated status updates, notifications, and detailed analytics with export capabilities.

## Features

### 🔐 Role-Based Access Control
- **Admin**: Full system access, manages choirs and leaders
- **Choir Leader**: Manages members, attendance, and payments for their choir
- **Choir Member**: Views personal attendance and payment history

### 👥 Member Management
- Register new choir members
- Generate unique registration numbers and QR codes
- Track member status (Active/Inactive)
- Member profile management

### ✅ Attendance Tracking
- Create attendance sessions for different event types
- Manual attendance marking or QR code scanning
- Automatic late/absent status based on timing
- Attendance history and analytics

### 💰 Payment Management
- Payments, contributions (monthly, special) for members or choirs, and
  multi-level Treasurers (choir, parish, decania, jimbo, taifa)
- Numbered, QR-verifiable official receipts; reversals and corrections with a
  reason, never deletion
- Expenses, a cash book with daily closing, treasurer report and year-end
  statements
- See [docs/PAYMENTS.md](docs/PAYMENTS.md) for the rules and the database
  design

### 🤖 Automation
- Automatic member status updates based on attendance and payments
- Smart notifications and reminders
- Status change alerts

### 📊 Reports & Analytics
- Attendance reports and statistics
- Payment summaries
- Member activity reports
- Export to PDF and Excel

### 🔔 Notifications
- Practice reminders
- Payment reminders
- Absence warnings
- Status change notifications

## Technology Stack

- **Frontend**: Flutter (Cross-platform: Android, iOS, Web)
- **Backend**: Supabase (PostgreSQL database, Authentication, Storage, and
  real-time subscriptions)
- **State Management**: Provider + GetX
- **Database**: PostgreSQL (via Supabase)
- **Authentication**: Supabase Auth
- **File Export**: PDF & Excel generation (using pdf & excel packages)
- **QR Code**: Generation (qr_flutter) and scanning (mobile_scanner)
- **Notifications**: Local notifications and push notifications
- **Form Handling**: Flutter Form Builder with validators
- **UI Components**: Material Design with custom widgets
- **Localization**: Multi-language support (English & Swahili)

## Getting Started

### Prerequisites

- Flutter SDK (>= 3.9.0)
- Supabase account
- Android Studio / VS Code
- Git

### Installation

1. **Clone the repository**
   ```bash
   git clone https://github.com/your-username/choir-management-system.git
   cd choir-management-system
   ```

2. **Install dependencies**
   ```bash
   flutter pub get
   ```

3. **Supabase setup**
   - Create a Supabase project and apply the reviewed SQL schema and RLS
     policies before creating any user accounts.
   - Copy `env/development.json.example` to `env/development.json` and set
     its `SUPABASE_URL` and `SUPABASE_ANON_KEY` values. This file is ignored
     by Git.

4. **Run the application**
   ```bash
   flutter run --dart-define-from-file=env/development.json
   ```

## Features Implementation Status

- [x] Project setup and dependencies
- [x] Database schema design  
- [x] Authentication system
- [x] Basic UI structure and navigation
- [x] Choir management functionality
- [x] Member registration module
- [x] Attendance tracking system
- [x] QR code generation and scanning
- [x] Payment management
- [x] Automated status updates
- [x] Notifications system
- [x] Reports and analytics
- [x] Data export (PDF/Excel)
- [x] Testing and error handling

## User Roles & Permissions

### Administrator
- Create and manage choirs
- Assign choir leaders
- View system-wide reports
- Manage all users
- System configuration

### Choir Leader
- Register choir members
- Take attendance
- Record payments
- View choir reports
- Manage choir settings

### Choir Member
- View personal attendance history
- View payment status
- Receive notifications
- Update profile information

## 🚀 Implemented Features

### Core Modules
- **Authentication System**: Secure login/logout with session management
- **Choir Management**: Create, update, delete choirs with leader assignment
- **Member Registration**: Add members with auto-generated registration numbers and QR codes
- **Attendance Tracking**: Create sessions, mark attendance manually or via QR scanning
- **Payment Management**: Record payments, track outstanding fees, multiple payment methods
- **Automated Member Status**: Rule-based status updates based on attendance and payments
- **Notification System**: Push notifications for reminders and announcements
- **Reports & Analytics**: Comprehensive reports with charts and statistics
- **Data Export**: Export reports to PDF and Excel formats

### Technical Features
- **QR Code Integration**: Generate unique QR codes for members and scan for attendance
- **Real-time Updates**: Live data synchronization across devices
- **Offline Capability**: Local data storage with sync when online
- **Multi-language Support**: English and Swahili localization
- **Error Handling**: Comprehensive error handling with user-friendly messages
- **Responsive Design**: Works on mobile, tablet, and web platforms
- **Security**: Role-based access control and secure data handling

### Automation Features
- **Smart Status Updates**: Automatically update member status based on attendance and payment patterns
- **Attendance Rules**: Configurable rules for late arrival and absence tracking
- **Payment Reminders**: Automatic notifications for overdue payments
- **Session Management**: Auto-close attendance sessions after grace period

---

**Deployment note**: Database schema and Row Level Security policies must be
applied in Supabase before deployment. The browser application does not create
or migrate database tables at startup. Build credentials are supplied with
`--dart-define` or `--dart-define-from-file`; never commit real credentials.


## Public address (certificate QR codes)

Certificate QR codes link to `<PUBLIC_URL>/?verify=<code>`. Set `PUBLIC_URL` to
the address the app is served from, for example `https://choirs.example.org`:

- **Local run:** `PUBLIC_URL` in `env/development.json` (see the example file).
- **Release builds:** a repository variable named `PUBLIC_URL` (Settings >
  Secrets and variables > Actions > Variables); `release.yml` passes it to the
  web, APK and app bundle builds.

On the web, an empty `PUBLIC_URL` falls back to the address the page was
opened from. The Android app has no such address, so it needs the variable.

## Music: searching the web

"Search the web" in the music library finds songs on swahilimusicnotes.com
through two Supabase Edge Functions (`search-swahili-music` and
`fetch-music-file`, in `supabase/functions`). It is **off by default**: the
button is hidden unless the build is given `MUSIC_WEB_SEARCH=true` (in
`env/development.json`, or as a `--dart-define`). Turn it on only after the two
functions are deployed to your Supabase project. When it is on and the search
fails, the screen says it is not available instead of "no results".
