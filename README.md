# BitHabit — Personal iOS Habit Tracker (Free / Windows / Google Sheets)

A HabitKit-inspired iOS habit tracker built for personal use at **$0 cost**, authored on **Windows**, tested and compiled in the cloud via **GitHub Actions (`macos-latest`)**, and backed by **Google Sheets**.

---

## Features

### Habits & Daily Tracking
- **Rich Habit Config:** Name, description, custom color, SF Symbol icon, **Build** vs. **Quit** mode, category, **Time of Day** (`Morning`, `Afternoon`, `Evening`, `Anytime`), **Habit Stacking Cue**, and **Pin to Top**.
- **Flexible Tracking:** **Yes / No** (multi-tap repetitions), **Count / Amount** (`km`, `pages`, `minutes`, `glasses`, etc.) with inline `+1` quick-tap on cards, or **Sub-Checklist Steps** for multi-step routines.
- **Goals & Quit Rewards:** Fixed weekdays or **X Times / Week** flexible goals, optional **Challenge Targets** (e.g., 30-day challenge), plus **Quit Clean Timer & Daily Savings (`$`)** counter.
- **Rest Days & Pause:** Per-habit **Pause Until Date** or global **Vacation Mode** (marks rest days across all active habits without breaking streaks).
- **Dashboard UX:** Today's Progress Ring, **Today / Yesterday** backfill switcher, category filter pills, search bar, **Compact Checklist** (with left/right swipe actions) vs. **Commit Grid** view, **Smart Sort** (`Manual`, `Incomplete First`, `Highest Streak`, `Category`), **Guided Daily Review** stepper, drag-to-reorder, **Duplicate**, and **Archive/Restore**.

### Visualizations, Timer & Insights
- **GitHub Commit Grids:** 12w/20w/26w grids on cards and labeled 52-week grids on detail views (**Squares** or **Dots** tile style), plus a **52-Week All-Habits Master Grid** (tappable to inspect any day).
- **Calendar & Notes:** Interactive **Monthly Calendar** with dynamic monthly completion stats, **Starred Notes**, quick mood tags, and a searchable **Notes Journal**.
- **`Swift Charts` & Wrapped:** 30-day consistency & progress trend charts, 90-day weekday breakdown, habit-pair correlations, milestone badges (`7d`–`365d`), **This Week vs. Last Week** delta, **BitHabit Wrapped** summary cards, and **Shareable Streak Poster** (`PNG`).
- **Focus Timer & Live Activity:** Built-in Countdown/Stopwatch timer that logs directly to timed habits and supports Lock Screen / Dynamic Island Live Activities.

### Reminders, Shortcuts, Security & Backup
- **Smart Notifications:** Rolling 7-day per-habit reminders (auto-skips today if already done/rested) with **Mark Done**, **Snooze 1 hr**, and **Rest Day** actions, plus a global **Daily Check-In** reminder that opens **Daily Review**.
- **Siri & Apple Health Automations:** Native `Log Habit` Siri/Shortcuts intent (`"Hey Siri, log Read in BitHabit"`)—pair with Apple's **Shortcuts** app to auto-log Apple Health metrics (`Steps`, `Workouts`, `Sleep`) without paid Apple Developer entitlements.
- **Offline-First + Batch Sync:** Local JSON cache + persistent offline mutation queue (`pendingOps`) with `batchUpsertLogs`, **Test Ping**, sync status timestamp, and **JSON/CSV Export & JSON Restore**.
- **Themes, Privacy & Widgets:** **System / Light / Dark / OLED Black** themes, custom app accent color, optional **Face ID / Passcode** lock, and Home/Lock Screen widgets (**Commit Grid**, **Today's Checklist + Lock Screen Circular/Rectangular/Inline**, **7-Day Multi-Habit Matrix**) with `bithabit://` deep-linking.

---

## Project Structure
```text
├── backend/Code.gs                   # Google Apps Script JSON API + Drive backup
├── HabitTrackerApp/                  # SwiftUI iOS app views, store, timer & intents
├── HabitTrackerWidget/               # WidgetKit Home/Lock Screen widgets & Live Activity
├── Shared/                           # Cross-target Models, SheetsClient & ContributionGridView
├── BitHabitTests/BitHabitTests.swift # XCTest unit test suite
├── widgets/scriptable-habit-widget.js# Optional zero-extension Scriptable widget fallback
├── project.yml                       # XcodeGen configuration
└── .github/workflows/build-ipa.yml   # GitHub Actions macOS CI (tests + unsigned .ipa)
```

---

## Step 1: Set Up Google Sheets Database (5 mins)
1. Go to [Google Sheets](https://sheets.google.com) and create a blank spreadsheet (e.g., `BitHabit DB`).
2. Click **Extensions → Apps Script**.
3. Replace starter code with [backend/Code.gs](backend/Code.gs).
4. Click **Save**, select `setupDatabase` in the toolbar dropdown, and click **Run** (approve permissions).
5. Open **Execution Log** and copy your generated **`API_TOKEN`**.
6. Click **Deploy → New deployment**:
   - Type: **Web app**
   - Execute as: **Me**
   - Who has access: **Anyone**
7. Click **Deploy** and copy the **Web app URL**.
8. *(Optional)* In Apps Script **Triggers**, add a weekly time-driven trigger for `backupToDrive` to automatically save JSON backups into a `BitHabit Backups` folder in Google Drive.

---

## Step 2: Test & Build the `.ipa` on GitHub Actions (No Mac Needed)
1. Push this folder to GitHub (`main` branch).
   - *Tip:* Public repos get unlimited free `macos-latest` CI minutes; private repos get 200 free macOS minutes/month.
2. GitHub Actions ([build-ipa.yml](.github/workflows/build-ipa.yml)) automatically runs `xcodegen generate`, executes **`BitHabitTests`** on the iOS Simulator, and builds **`HabitTracker-unsigned.ipa`**.
3. Download the **`HabitTracker-unsigned-ipa`** artifact from the **Actions** tab and unzip it.

---

## Step 3: Sideload onto iPhone (Free Apple ID)
1. Install **SideStore** on your iPhone using your Windows PC once (follow [sidestore.io](https://sidestore.io) pairing instructions).
2. Open `HabitTracker-unsigned.ipa` inside **SideStore** on your iPhone (keep **HabitTrackerWidget** enabled when asked about extensions so widgets are signed too).
3. SideStore refreshes certificates automatically over Wi-Fi every 7 days—no PC needed afterward.

---

## Step 4: Connect App & Widgets
1. Open **BitHabit** on your iPhone and complete the **Guided Setup Walkthrough** (or open **Settings**).
2. Paste your **Apps Script Web App URL** and **`API_TOKEN`**, tap **Test Ping**, then **Save & Sync**.
3. **For Home & Lock Screen Widgets:**
   - Add **BitHabit Commit Grid**, **Today's Checklist**, or **Multi-Habit Streak Matrix** on your Home/Lock Screen.
   - Use **Copy Script URL** / **Copy Token** in BitHabit **Settings**, then long-press the widget → **Edit Widget** → paste both (this lets widgets sync directly with Google Sheets without needing paid Apple App Groups).
   - *Alternative:* Use [widgets/scriptable-habit-widget.js](widgets/scriptable-habit-widget.js) inside the free **Scriptable** app if you want widgets without using an extra Apple ID slot.
