/**
 * BitHabit - Google Apps Script Backend
 * --------------------------------------------------
 * 1. Create a blank Google Sheet.
 * 2. Open Extensions -> Apps Script, paste this file into Code.gs.
 * 3. Run `setupDatabase()` once from the Apps Script editor (creates tabs & prints API_TOKEN).
 * 4. Click Deploy -> New deployment -> Web app:
 *      - Execute as: Me
 *      - Who has access: Anyone
 * 5. Copy the Web App URL and your API_TOKEN into BitHabit Settings.
 */

const SHEET_HABITS = "Habits";
const SHEET_LOGS = "Logs";
const SHEET_SETTINGS = "Settings";

const HABIT_HEADERS = [
  "id",
  "name",
  "description",
  "icon",
  "color_hex",
  "mode",
  "tracking_type",
  "unit",
  "daily_target",
  "category",
  "sort_order",
  "is_archived",
  "is_pinned",
  "paused_until",
  "goal_days",
  "reminder_enabled",
  "reminder_time",
  "reminder_days",
  "scheduled_days",
  "frequency_type",
  "weekly_target",
  "cost_per_day",
  "quit_start_date",
  "time_of_day",
  "stacking_cue",
  "checklist_items",
  "created_at"
];

const LOG_HEADERS = [
  "id",
  "habit_id",
  "date",
  "value",
  "is_rest_day",
  "completed_steps",
  "is_starred",
  "note",
  "updated_at"
];

const SETTINGS_HEADERS = [
  "key",
  "value"
];

function setupDatabase() {
  const ss = SpreadsheetApp.getActiveSpreadsheet();
  ensureSheet_(ss, SHEET_HABITS, HABIT_HEADERS);
  ensureSheet_(ss, SHEET_LOGS, LOG_HEADERS);
  const settingsSheet = ensureSheet_(ss, SHEET_SETTINGS, SETTINGS_HEADERS);

  if (settingsSheet.getLastRow() < 2) {
    const defaults = [
      ["theme", "system"],
      ["accent_color_hex", "#22C55E"],
      ["tile_shape", "rounded"],
      ["grid_weeks", "20"],
      ["daily_checkin_enabled", "false"],
      ["daily_checkin_time", "21:00"],
      ["privacy_lock_enabled", "false"],
      ["sheet_url", ""],
      ["vacation_mode_until", ""],
      ["categories_json", JSON.stringify(["Health", "Fitness", "Study", "Mindfulness", "Productivity", "Quit"])]
    ];
    settingsSheet.getRange(2, 1, defaults.length, 2).setValues(defaults);
  }

  const props = PropertiesService.getScriptProperties();
  let token = props.getProperty("API_TOKEN");
  if (!token) {
    token = Utilities.getUuid().replace(/-/g, "");
    props.setProperty("API_TOKEN", token);
  }

  Logger.log("BitHabit database initialized.");
  Logger.log("Your API_TOKEN: " + token);
}

function doGet(e) {
  try {
    const params = (e && e.parameter) || {};
    authorize_(params.token);

    const action = params.action || "bootstrap";
    if (action === "bootstrap") {
      return jsonResponse_({ ok: true, data: getBootstrapData_() });
    }
    if (action === "ping") {
      return jsonResponse_({ ok: true, timestamp: new Date().toISOString() });
    }
    return jsonResponse_({ ok: false, error: "Unknown GET action: " + action });
  } catch (err) {
    return jsonResponse_({ ok: false, error: err.message || String(err) });
  }
}

function doPost(e) {
  const lock = LockService.getScriptLock();
  lock.waitLock(15000);
  try {
    const body = parseJsonBody_(e);
    authorize_(body.token || (e && e.parameter && e.parameter.token));

    const action = body.action;
    let result = {};

    switch (action) {
      case "upsertHabit":
        result = upsertHabit_(body.habit);
        break;
      case "reorderHabits":
        result = reorderHabits_(body.orderedIds || []);
        break;
      case "archiveHabit":
        result = setHabitArchived_(body.habitId, Boolean(body.isArchived));
        break;
      case "deleteHabit":
        result = deleteHabit_(body.habitId);
        break;
      case "upsertLog":
        result = upsertLog_(body.log);
        break;
      case "batchUpsertLogs":
        result = batchUpsertLogs_(body.logs || []);
        break;
      case "incrementLog":
        result = incrementLog_(body.habitId, body.date, Number(body.delta || 1));
        break;
      case "updateSettings":
        result = updateSettings_(body.settings || {});
        break;
      default:
        return jsonResponse_({ ok: false, error: "Unknown POST action: " + action });
    }

    return jsonResponse_({ ok: true, data: result });
  } catch (err) {
    return jsonResponse_({ ok: false, error: err.message || String(err) });
  } finally {
    lock.releaseLock();
  }
}

// --- Data Operations ---

function getBootstrapData_() {
  const ss = SpreadsheetApp.getActiveSpreadsheet();
  const habitRows = readObjects_(ensureSheet_(ss, SHEET_HABITS, HABIT_HEADERS));
  const logRows = readObjects_(ensureSheet_(ss, SHEET_LOGS, LOG_HEADERS));
  const settingRows = readObjects_(ensureSheet_(ss, SHEET_SETTINGS, SETTINGS_HEADERS));

  const habits = habitRows.map(function (r) {
    return {
      id: String(r.id),
      name: String(r.name || ""),
      description: String(r.description || ""),
      icon: String(r.icon || "checkmark.circle.fill"),
      colorHex: String(r.color_hex || "#22C55E"),
      mode: String(r.mode || "build"),
      trackingType: String(r.tracking_type || "yesNo"),
      unit: String(r.unit || ""),
      dailyTarget: Number(r.daily_target || 1),
      category: String(r.category || "Health"),
      sortOrder: Number(r.sort_order || 0),
      isArchived: toBool_(r.is_archived),
      isPinned: toBool_(r.is_pinned),
      pausedUntil: String(r.paused_until || ""),
      goalDays: Number(r.goal_days || 0),
      reminderEnabled: toBool_(r.reminder_enabled),
      reminderTime: String(r.reminder_time || "09:00"),
      reminderDays: parseJsonSafe_(r.reminder_days, [1, 2, 3, 4, 5, 6, 7]),
      scheduledDays: parseJsonSafe_(r.scheduled_days, [1, 2, 3, 4, 5, 6, 7]),
      frequencyType: String(r.frequency_type || "daily"),
      weeklyTarget: Number(r.weekly_target || 3),
      costPerDay: Number(r.cost_per_day || 0),
      quitStartDate: String(r.quit_start_date || ""),
      timeOfDay: String(r.time_of_day || "anytime"),
      stackingCue: String(r.stacking_cue || ""),
      checklistItems: parseJsonSafe_(r.checklist_items, []),
      createdAt: String(r.created_at || new Date().toISOString())
    };
  });

  const logs = logRows.map(function (r) {
    return {
      id: String(r.id),
      habitId: String(r.habit_id),
      date: normalizeDateString_(r.date),
      value: Number(r.value || 0),
      isRestDay: toBool_(r.is_rest_day),
      completedSteps: parseJsonSafe_(r.completed_steps, []),
      isStarred: toBool_(r.is_starred),
      note: String(r.note || ""),
      updatedAt: String(r.updated_at || new Date().toISOString())
    };
  });

  const settingsMap = {};
  settingRows.forEach(function (r) {
    settingsMap[String(r.key)] = r.value;
  });

  const settings = {
    theme: String(settingsMap.theme || "system"),
    accentColorHex: String(settingsMap.accent_color_hex || "#22C55E"),
    tileShape: String(settingsMap.tile_shape || "rounded"),
    gridWeeks: Number(settingsMap.grid_weeks || 20),
    dailyCheckinEnabled: toBool_(settingsMap.daily_checkin_enabled),
    dailyCheckinTime: String(settingsMap.daily_checkin_time || "21:00"),
    privacyLockEnabled: toBool_(settingsMap.privacy_lock_enabled),
    sheetURL: String(settingsMap.sheet_url || ""),
    vacationModeUntil: String(settingsMap.vacation_mode_until || ""),
    categories: parseJsonSafe_(
      settingsMap.categories_json,
      ["Health", "Fitness", "Study", "Mindfulness", "Productivity", "Quit"]
    )
  };

  return { habits: habits, logs: logs, settings: settings };
}

function upsertHabit_(habit) {
  if (!habit || !habit.id) throw new Error("Missing habit.id");
  const ss = SpreadsheetApp.getActiveSpreadsheet();
  const sheet = ensureSheet_(ss, SHEET_HABITS, HABIT_HEADERS);

  const rowObj = {
    id: String(habit.id),
    name: String(habit.name || ""),
    description: String(habit.description || ""),
    icon: String(habit.icon || "checkmark.circle.fill"),
    color_hex: String(habit.colorHex || "#22C55E"),
    mode: String(habit.mode || "build"),
    tracking_type: String(habit.trackingType || "yesNo"),
    unit: String(habit.unit || ""),
    daily_target: Number(habit.dailyTarget || 1),
    category: String(habit.category || "Health"),
    sort_order: Number(habit.sortOrder || 0),
    is_archived: Boolean(habit.isArchived),
    is_pinned: Boolean(habit.isPinned),
    paused_until: String(habit.pausedUntil || ""),
    goal_days: Number(habit.goalDays || 0),
    reminder_enabled: Boolean(habit.reminderEnabled),
    reminder_time: String(habit.reminderTime || "09:00"),
    reminder_days: JSON.stringify(habit.reminderDays || [1, 2, 3, 4, 5, 6, 7]),
    scheduled_days: JSON.stringify(habit.scheduledDays || [1, 2, 3, 4, 5, 6, 7]),
    frequency_type: String(habit.frequencyType || "daily"),
    weekly_target: Number(habit.weeklyTarget || 3),
    cost_per_day: Number(habit.costPerDay || 0),
    quit_start_date: String(habit.quitStartDate || ""),
    time_of_day: String(habit.timeOfDay || "anytime"),
    stacking_cue: String(habit.stackingCue || ""),
    checklist_items: JSON.stringify(habit.checklistItems || []),
    created_at: String(habit.createdAt || new Date().toISOString())
  };

  const headers = getHeaders_(sheet);
  const rowValues = headers.map(function (h) { return rowObj.hasOwnProperty(h) ? rowObj[h] : ""; });
  const rowIndex = findRowIndexByHeader_(sheet, "id", String(habit.id));
  if (rowIndex > 0) {
    sheet.getRange(rowIndex, 1, 1, headers.length).setValues([rowValues]);
  } else {
    sheet.appendRow(rowValues);
  }
  return { id: habit.id };
}

function reorderHabits_(orderedIds) {
  const ss = SpreadsheetApp.getActiveSpreadsheet();
  const sheet = ensureSheet_(ss, SHEET_HABITS, HABIT_HEADERS);
  const lastRow = sheet.getLastRow();
  if (lastRow < 2) return { updated: 0 };

  const headers = getHeaders_(sheet);
  const idCol = headers.indexOf("id") + 1;
  const sortCol = headers.indexOf("sort_order") + 1;
  const ids = sheet.getRange(2, idCol, lastRow - 1, 1).getValues();
  const orderMap = {};
  orderedIds.forEach(function (id, idx) {
    orderMap[String(id)] = idx;
  });

  const newSortValues = ids.map(function (row, idx) {
    const id = String(row[0]);
    return [orderMap.hasOwnProperty(id) ? orderMap[id] : idx + orderedIds.length];
  });
  sheet.getRange(2, sortCol, newSortValues.length, 1).setValues(newSortValues);
  return { updated: newSortValues.length };
}

function setHabitArchived_(habitId, isArchived) {
  const ss = SpreadsheetApp.getActiveSpreadsheet();
  const sheet = ensureSheet_(ss, SHEET_HABITS, HABIT_HEADERS);
  const headers = getHeaders_(sheet);
  const rowIndex = findRowIndexByHeader_(sheet, "id", String(habitId));
  if (rowIndex < 0) throw new Error("Habit not found: " + habitId);
  const archivedCol = headers.indexOf("is_archived") + 1;
  sheet.getRange(rowIndex, archivedCol).setValue(Boolean(isArchived));
  return { id: habitId, isArchived: Boolean(isArchived) };
}

function deleteHabit_(habitId) {
  const ss = SpreadsheetApp.getActiveSpreadsheet();
  const habitSheet = ensureSheet_(ss, SHEET_HABITS, HABIT_HEADERS);
  const rowIndex = findRowIndexByHeader_(habitSheet, "id", String(habitId));
  if (rowIndex > 0) {
    habitSheet.deleteRow(rowIndex);
  }

  const logSheet = ensureSheet_(ss, SHEET_LOGS, LOG_HEADERS);
  const lastRow = logSheet.getLastRow();
  if (lastRow >= 2) {
    const habitCol = getHeaders_(logSheet).indexOf("habit_id") + 1;
    const values = logSheet.getRange(2, habitCol, lastRow - 1, 1).getValues();
    for (let i = values.length - 1; i >= 0; i--) {
      if (String(values[i][0]) === String(habitId)) {
        logSheet.deleteRow(i + 2);
      }
    }
  }
  return { deleted: habitId };
}

function upsertLog_(log) {
  if (!log || !log.habitId || !log.date) {
    throw new Error("Missing log.habitId or log.date");
  }
  const ss = SpreadsheetApp.getActiveSpreadsheet();
  const sheet = ensureSheet_(ss, SHEET_LOGS, LOG_HEADERS);
  const headers = getHeaders_(sheet);
  const logId = String(log.id || (log.habitId + "_" + log.date));

  const rowObj = {
    id: logId,
    habit_id: String(log.habitId),
    date: String(log.date),
    value: Number(log.value || 0),
    is_rest_day: Boolean(log.isRestDay),
    completed_steps: JSON.stringify(log.completedSteps || []),
    is_starred: Boolean(log.isStarred),
    note: String(log.note || ""),
    updated_at: String(log.updatedAt || new Date().toISOString())
  };

  const rowValues = headers.map(function (h) { return rowObj.hasOwnProperty(h) ? rowObj[h] : ""; });
  const rowIndex = findLogRowIndex_(sheet, String(log.habitId), String(log.date));
  if (rowIndex > 0) {
    sheet.getRange(rowIndex, 1, 1, headers.length).setValues([rowValues]);
  } else {
    sheet.appendRow(rowValues);
  }
  return { id: logId, value: Number(log.value || 0) };
}

function batchUpsertLogs_(logs) {
  if (!Array.isArray(logs) || logs.length === 0) return { count: 0 };
  const ss = SpreadsheetApp.getActiveSpreadsheet();
  const sheet = ensureSheet_(ss, SHEET_LOGS, LOG_HEADERS);
  const headers = getHeaders_(sheet);
  const lastRow = sheet.getLastRow();

  const existingRowByKey = {};
  if (lastRow >= 2) {
    const habitCol = headers.indexOf("habit_id") + 1;
    const dateCol = headers.indexOf("date") + 1;
    const habitVals = sheet.getRange(2, habitCol, lastRow - 1, 1).getValues();
    const dateVals = sheet.getRange(2, dateCol, lastRow - 1, 1).getValues();
    for (let i = 0; i < habitVals.length; i++) {
      const key = String(habitVals[i][0]) + "_" + normalizeDateString_(dateVals[i][0]);
      existingRowByKey[key] = i + 2;
    }
  }

  const toAppend = [];
  logs.forEach(function (log) {
    if (!log || !log.habitId || !log.date) return;
    const key = String(log.habitId) + "_" + String(log.date);
    const logId = String(log.id || key);
    const rowObj = {
      id: logId,
      habit_id: String(log.habitId),
      date: String(log.date),
      value: Number(log.value || 0),
      is_rest_day: Boolean(log.isRestDay),
      completed_steps: JSON.stringify(log.completedSteps || []),
      is_starred: Boolean(log.isStarred),
      note: String(log.note || ""),
      updated_at: String(log.updatedAt || new Date().toISOString())
    };
    const rowValues = headers.map(function (h) { return rowObj.hasOwnProperty(h) ? rowObj[h] : ""; });
    if (existingRowByKey.hasOwnProperty(key)) {
      sheet.getRange(existingRowByKey[key], 1, 1, headers.length).setValues([rowValues]);
    } else {
      toAppend.push(rowValues);
    }
  });

  if (toAppend.length > 0) {
    sheet.getRange(sheet.getLastRow() + 1, 1, toAppend.length, headers.length).setValues(toAppend);
  }
  return { count: logs.length };
}

function incrementLog_(habitId, dateStr, delta) {
  if (!habitId || !dateStr) throw new Error("Missing habitId or date");
  const ss = SpreadsheetApp.getActiveSpreadsheet();
  const sheet = ensureSheet_(ss, SHEET_LOGS, LOG_HEADERS);
  const headers = getHeaders_(sheet);
  const valCol = headers.indexOf("value") + 1;
  const restCol = headers.indexOf("is_rest_day") + 1;
  const updatedCol = headers.indexOf("updated_at") + 1;
  const rowIndex = findLogRowIndex_(sheet, String(habitId), String(dateStr));
  const nowIso = new Date().toISOString();

  if (rowIndex > 0) {
    const current = Number(sheet.getRange(rowIndex, valCol).getValue() || 0);
    const nextVal = Math.max(0, current + delta);
    sheet.getRange(rowIndex, valCol).setValue(nextVal);
    if (restCol > 0) sheet.getRange(rowIndex, restCol).setValue(false);
    sheet.getRange(rowIndex, updatedCol).setValue(nowIso);
    return { habitId: habitId, date: dateStr, value: nextVal };
  } else {
    const nextVal = Math.max(0, delta);
    const logId = habitId + "_" + dateStr;
    const rowObj = {
      id: logId,
      habit_id: String(habitId),
      date: String(dateStr),
      value: nextVal,
      is_rest_day: false,
      is_starred: false,
      note: "",
      updated_at: nowIso
    };
    sheet.appendRow(headers.map(function (h) { return rowObj.hasOwnProperty(h) ? rowObj[h] : ""; }));
    return { habitId: habitId, date: dateStr, value: nextVal };
  }
}

function updateSettings_(settings) {
  const ss = SpreadsheetApp.getActiveSpreadsheet();
  const sheet = ensureSheet_(ss, SHEET_SETTINGS, SETTINGS_HEADERS);
  const kvPairs = {
    theme: String(settings.theme || "system"),
    accent_color_hex: String(settings.accentColorHex || "#22C55E"),
    tile_shape: String(settings.tileShape || "rounded"),
    grid_weeks: String(Number(settings.gridWeeks || 20)),
    daily_checkin_enabled: String(Boolean(settings.dailyCheckinEnabled)),
    daily_checkin_time: String(settings.dailyCheckinTime || "21:00"),
    privacy_lock_enabled: String(Boolean(settings.privacyLockEnabled)),
    sheet_url: String(settings.sheetURL || ""),
    vacation_mode_until: String(settings.vacationModeUntil || ""),
    categories_json: JSON.stringify(settings.categories || ["Health", "Fitness", "Study", "Mindfulness", "Productivity", "Quit"])
  };

  Object.keys(kvPairs).forEach(function (k) {
    const idx = findRowIndexByHeader_(sheet, "key", k);
    if (idx > 0) {
      sheet.getRange(idx, 2).setValue(kvPairs[k]);
    } else {
      sheet.appendRow([k, kvPairs[k]]);
    }
  });
  return settings;
}

// --- Helpers ---

function authorize_(providedToken) {
  const expected = PropertiesService.getScriptProperties().getProperty("API_TOKEN");
  if (!expected) {
    throw new Error("Server API_TOKEN is not configured. Run setupDatabase() in Apps Script.");
  }
  if (!providedToken || String(providedToken) !== String(expected)) {
    throw new Error("Unauthorized: invalid API token.");
  }
}

function ensureSheet_(ss, name, expectedHeaders) {
  let sheet = ss.getSheetByName(name);
  if (!sheet) {
    sheet = ss.insertSheet(name);
  }
  if (sheet.getLastRow() === 0) {
    sheet.appendRow(expectedHeaders);
    sheet.setFrozenRows(1);
    return sheet;
  }
  // Auto-migrate any newly added columns seamlessly
  const existing = getHeaders_(sheet);
  const missing = expectedHeaders.filter(function (h) { return existing.indexOf(h) === -1; });
  if (missing.length > 0) {
    sheet.getRange(1, existing.length + 1, 1, missing.length).setValues([missing]);
  }
  return sheet;
}

function getHeaders_(sheet) {
  const lastCol = Math.max(1, sheet.getLastColumn());
  return sheet.getRange(1, 1, 1, lastCol).getValues()[0].map(String);
}

function readObjects_(sheet) {
  const lastRow = sheet.getLastRow();
  if (lastRow < 2) return [];
  const headers = getHeaders_(sheet);
  const rows = sheet.getRange(2, 1, lastRow - 1, headers.length).getValues();
  return rows
    .filter(function (row) {
      return row.some(function (cell) { return cell !== "" && cell !== null; });
    })
    .map(function (row) {
      const obj = {};
      headers.forEach(function (h, i) {
        obj[h] = row[i];
      });
      return obj;
    });
}

function findRowIndexByHeader_(sheet, headerName, targetValue) {
  const lastRow = sheet.getLastRow();
  if (lastRow < 2) return -1;
  const colIndex = getHeaders_(sheet).indexOf(headerName) + 1;
  if (colIndex < 1) return -1;
  const values = sheet.getRange(2, colIndex, lastRow - 1, 1).getValues();
  for (let i = 0; i < values.length; i++) {
    if (String(values[i][0]) === targetValue) return i + 2;
  }
  return -1;
}

function findLogRowIndex_(sheet, habitId, dateStr) {
  const lastRow = sheet.getLastRow();
  if (lastRow < 2) return -1;
  const headers = getHeaders_(sheet);
  const habitCol = headers.indexOf("habit_id") + 1;
  const dateCol = headers.indexOf("date") + 1;
  if (habitCol < 1 || dateCol < 1) return -1;
  const habitVals = sheet.getRange(2, habitCol, lastRow - 1, 1).getValues();
  const dateVals = sheet.getRange(2, dateCol, lastRow - 1, 1).getValues();
  for (let i = 0; i < habitVals.length; i++) {
    if (String(habitVals[i][0]) === habitId && normalizeDateString_(dateVals[i][0]) === dateStr) {
      return i + 2;
    }
  }
  return -1;
}

function normalizeDateString_(val) {
  if (val instanceof Date) {
    return Utilities.formatDate(val, Session.getScriptTimeZone(), "yyyy-MM-dd");
  }
  return String(val || "").slice(0, 10);
}

function parseJsonBody_(e) {
  if (!e || !e.postData || !e.postData.contents) return {};
  return JSON.parse(e.postData.contents);
}

function parseJsonSafe_(val, fallback) {
  if (Array.isArray(val)) return val;
  try {
    return JSON.parse(String(val));
  } catch (e) {
    return fallback;
  }
}

function toBool_(val) {
  if (typeof val === "boolean") return val;
  return String(val).toLowerCase() === "true";
}

function jsonResponse_(payload) {
  return ContentService
    .createTextOutput(JSON.stringify(payload))
    .setMimeType(ContentService.MimeType.JSON);
}

/**
 * Optional: Attach to a weekly time-driven Apps Script trigger to save JSON snapshots in Google Drive.
 */
function backupToDrive() {
  const data = getBootstrapData_();
  const stamp = Utilities.formatDate(new Date(), Session.getScriptTimeZone(), "yyyy-MM-dd");
  const folderName = "BitHabit Backups";
  const folders = DriveApp.getFoldersByName(folderName);
  const folder = folders.hasNext() ? folders.next() : DriveApp.createFolder(folderName);
  folder.createFile("BitHabit-Backup-" + stamp + ".json", JSON.stringify(data, null, 2), MimeType.PLAIN_TEXT);
  Logger.log("Saved backup snapshot for " + stamp);
}
