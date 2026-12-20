// Optional Zero-Signing-Overhead Home Screen Widget for iOS "Scriptable" (Free on App Store)
// Use this if you want Home Screen widgets without spending an extra App ID slot on SideStore.
//
// Setup in Scriptable:
// 1. Paste this script into a new Scriptable script.
// 2. Replace SCRIPT_URL and API_TOKEN below.
// 3. Add a Scriptable widget to your iOS Home Screen, select this script, and optionally pass
//    a habit name as the Widget Parameter (or leave blank for your first habit).

const SCRIPT_URL = "YOUR_APPS_SCRIPT_WEB_APP_URL";
const API_TOKEN = "YOUR_API_TOKEN";
const THEME_OVERRIDE = "auto"; // "auto" (from Sheet), "system", "light", or "dark"

const req = new Request(`${SCRIPT_URL}?action=bootstrap&token=${encodeURIComponent(API_TOKEN)}`);
const res = await req.loadJSON();
if (!res.ok) throw new Error(res.error || "Failed to load");

const { habits, logs, settings } = res.data;
const active = habits.filter(h => !h.isArchived).sort((a, b) => a.sortOrder - b.sortOrder);
const paramName = (args.widgetParameter || "").trim().toLowerCase();
const habit = (paramName ? active.find(h => h.name.toLowerCase() === paramName) : null) || active[0];

const theme = THEME_OVERRIDE === "auto" ? (settings.theme || "system") : THEME_OVERRIDE;
const isDark = theme === "dark" || (theme === "system" && Device.isUsingDarkAppearance());

const widget = new ListWidget();
widget.backgroundColor = isDark ? new Color("#17171B") : new Color("#FFFFFF");
widget.setPadding(12, 12, 12, 12);

if (!habit) {
  const t = widget.addText("No active habits");
  t.textColor = isDark ? Color.white() : Color.black();
  Script.setWidget(widget);
  Script.complete();
}

const logMap = {};
for (const l of logs) {
  if (l.habitId === habit.id) logMap[l.date] = l;
}

const header = widget.addText(habit.name);
header.font = Font.semiboldSystemFont(14);
header.textColor = isDark ? Color.white() : new Color("#141418");
widget.addSpacer(8);

const weeks = config.widgetFamily === "small" ? 8 : 18;
const today = new Date();
const weekday = today.getDay(); // 0=Sun..6=Sat
const totalDays = (weeks - 1) * 7 + (weekday + 1);
const start = new Date(today.getFullYear(), today.getMonth(), today.getDate() - (totalDays - 1));

const grid = widget.addStack();
grid.layoutHorizontally();
grid.spacing = 3;

let cursor = new Date(start);
for (let w = 0; w < weeks; w++) {
  const col = grid.addStack();
  col.layoutVertically();
  col.spacing = 3;
  for (let d = 0; d < 7; d++) {
    const cell = col.addStack();
    cell.size = new Size(10, 10);
    cell.cornerRadius = 2.5;
    if (w === weeks - 1 && d > weekday) {
      cell.backgroundColor = Color.clear();
    } else {
      const y = cursor.getFullYear();
      const m = String(cursor.getMonth() + 1).padStart(2, "0");
      const day = String(cursor.getDate()).padStart(2, "0");
      const key = `${y}-${m}-${day}`;
      const val = logMap[key]?.value ?? null;
      let alpha = 0;
      if (val !== null) {
        if (habit.mode === "quit") {
          alpha = val >= 1 || (habit.trackingType === "count" && val <= habit.dailyTarget) ? 1 : -1;
        } else if (val > 0) {
          alpha = Math.min(1, val / Math.max(1, habit.dailyTarget));
        }
      }
      if (alpha === -1) {
        cell.backgroundColor = new Color("#EF4444", 0.85);
      } else if (alpha > 0) {
        cell.backgroundColor = new Color(habit.colorHex, alpha >= 1 ? 1 : 0.35 + 0.5 * alpha);
      } else {
        cell.backgroundColor = isDark ? new Color("#FFFFFF", 0.1) : new Color("#000000", 0.07);
      }
      cursor.setDate(cursor.getDate() + 1);
    }
  }
}

Script.setWidget(widget);
Script.complete();
