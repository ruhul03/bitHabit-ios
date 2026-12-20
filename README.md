# BitHabit — Personal iOS Habit Tracker (Free / Windows / Google Sheets)

A HabitKit-inspired iOS habit tracker built for personal use at **$0 cost**, authored on **Windows**, compiled in the cloud via **GitHub Actions (`macos-latest`)**, and backed by **Google Sheets**.

## Features Included
- **Habits:** Name, description, custom color, SF Symbol icon, **Build** vs. **Quit** mode, daily repetition target.
- **Tracking:** **Yes / No** (supports multi-tap daily repetitions) or **Count** (`km`, `pages`, `minutes`, etc.).
- **Visualizations & Notes:** HabitKit-style **GitHub contribution heat map**, interactive **Monthly Calendar**, and **daily notes** per habit.
- **Organization:** Categories + filter bar, drag-and-drop reordering, and Archive/Restore.
- **Reminders:** Per-habit time + weekday reminders and global **Daily Check-In Reminder** (local iOS notifications, works offline).
- **Themes & Widgets:** **System / Light / Dark** theme across the app and Home Screen **WidgetKit** widgets (plus an optional zero-signing **Scriptable** widget in `widgets/scriptable-habit-widget.js`).

---

## Step 1: Set Up Google Sheets Database (5 mins)
1. Go to [Google Sheets](https://sheets.google.com) and create a new blank spreadsheet (e.g. `Habit Tracker DB`).
2. Click **Extensions → Apps Script**.
3. Delete any starter code and paste the contents of `backend/Code.gs`.
4. Click **Save**, select `setupDatabase` in the top toolbar dropdown, and click **Run** (grant permissions when prompted).
5. Open **Execution Log** (bottom panel) and copy your generated **`API_TOKEN`**.
6. Click **Deploy → New deployment**:
   - Type: **Web app**
   - Execute as: **Me**
   - Who has access: **Anyone**
7. Click **Deploy** and copy the **Web app URL**.

---

## Step 2: Build the `.ipa` on GitHub Actions (No Mac Needed)
1. Push this folder to a GitHub repository (`main` branch).
   - *Tip:* Public repos get unlimited free `macos-latest` CI minutes; private repos get 200 free macOS minutes/month.
2. Go to the **Actions** tab in GitHub → wait for **Build Unsigned iOS IPA** to finish (~3–4 mins).
3. Download the **`HabitTracker-unsigned-ipa`** artifact and unzip `HabitTracker-unsigned.ipa`.

---

## Step 3: Sideload onto iPhone (Free Apple ID)
1. Install **SideStore** on your iPhone using a Windows PC once (follow [sidestore.io](https://sidestore.io) pairing instructions).
2. Open `HabitTracker-unsigned.ipa` inside **SideStore** on your iPhone (when prompted about extensions, keep **HabitTrackerWidget** enabled so widgets are signed too).
3. SideStore refreshes the app automatically over Wi-Fi every 7 days without needing a PC again.

---

## Step 4: Connect App & Widgets
1. Open **BitHabit** on your iPhone → **Settings** (top-left menu `⋯` → Settings & Theme).
2. Paste your **Apps Script Web App URL** and **`API_TOKEN`**, then tap **Save & Sync Google Sheet**.
3. **For Home Screen Widgets:**
   - Long-press your Home Screen → `+` → search **BitHabit** → add **Habit Commit Grid** or **Today's Checklist**.
   - Long-press the widget → **Edit Widget** → paste your **Apps Script URL** and **API Token** (this lets the widget sync directly with Google Sheets without needing paid Apple App Groups).
   - *Alternative:* If you want to save an Apple ID slot, use `widgets/scriptable-habit-widget.js` inside the free **Scriptable** app.
