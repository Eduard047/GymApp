import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const [contractSource, androidDates, androidToday, androidViewModel, androidWorkoutDao,
  androidEnglish, androidUkrainian, androidRussian, iosDates, iosToday, iosWorkoutStore,
  pwaApp, pwaStyles, pwaRussian, pwaLiveWorkout, pwaIndex, pwaServiceWorker,
  pwaAppBundle, pwaStyleBundle, pwaRussianBundle, pwaLiveWorkoutBundle] =
  await Promise.all([
    readFile("shared/visible-date-today-metrics-v1.json", "utf8"),
    readFile("app/src/main/java/com/example/gymapp/util/DateTimeUtils.kt", "utf8"),
    readFile("app/src/main/java/com/example/gymapp/ui/screens/WorkoutListScreen.kt", "utf8"),
    readFile("app/src/main/java/com/example/gymapp/ui/viewmodel/WorkoutListViewModel.kt", "utf8"),
    readFile("app/src/main/java/com/example/gymapp/data/dao/WorkoutDao.kt", "utf8"),
    readFile("app/src/main/res/values/strings.xml", "utf8"),
    readFile("app/src/main/res/values-uk/strings.xml", "utf8"),
    readFile("app/src/main/res/values-ru/strings.xml", "utf8"),
    readFile("ios/GymApp-iOS/GymApp/App/AppLanguage.swift", "utf8"),
    readFile("ios/GymApp-iOS/GymApp/UI/Screens/WorkoutsView.swift", "utf8"),
    readFile("ios/GymApp-iOS/GymApp/Data/WorkoutStore.swift", "utf8"),
    readFile("pwa/app.js", "utf8"),
    readFile("pwa/styles.css", "utf8"),
    readFile("pwa/russian-text.js", "utf8"),
    readFile("pwa/live-workout.js", "utf8"),
    readFile("pwa/index.html", "utf8"),
    readFile("pwa/sw.js", "utf8"),
    readFile("pwa/app.v151.js", "utf8"),
    readFile("pwa/styles.v121.css", "utf8"),
    readFile("pwa/russian-text.v94.js", "utf8"),
    readFile("pwa/live-workout.v3.js", "utf8")
  ]);

const contract = JSON.parse(contractSource);

const nativeDateSurfaces = Object.fromEntries(await Promise.all([
  "app/src/main/java/com/example/gymapp/ui/screens/WorkoutDetailScreen.kt",
  "app/src/main/java/com/example/gymapp/ui/screens/PostWorkoutSummaryScreen.kt",
  "app/src/main/java/com/example/gymapp/ui/screens/AddWorkoutScreen.kt",
  "app/src/main/java/com/example/gymapp/ui/screens/ActiveWorkoutScreen.kt",
  "app/src/main/java/com/example/gymapp/ui/screens/FriendWorkoutPickerSheet.kt",
  "app/src/main/java/com/example/gymapp/ui/screens/PersistedDeleteConfirmationDialogs.kt",
  "app/src/main/java/com/example/gymapp/ui/screens/ExerciseProgressScreen.kt",
  "app/src/main/java/com/example/gymapp/ui/screens/ExerciseListScreen.kt",
  "app/src/main/java/com/example/gymapp/ui/screens/ProfileScreen.kt",
  "app/src/main/java/com/example/gymapp/ui/screens/AccountSettingsSheet.kt",
  "app/src/main/java/com/example/gymapp/ui/viewmodel/ExerciseProgressViewModel.kt",
  "app/src/main/java/com/example/gymapp/util/TimeOfDayFormat.kt",
  "ios/GymApp-iOS/GymApp/UI/Screens/AddWorkoutView.swift",
  "ios/GymApp-iOS/GymApp/UI/Screens/WorkoutDetailView.swift",
  "ios/GymApp-iOS/GymApp/UI/Screens/ProgressView.swift",
  "ios/GymApp-iOS/GymApp/UI/Screens/LeaderboardView.swift",
  "ios/GymApp-iOS/GymApp/UI/Screens/AccountSettingsView.swift",
  "ios/GymApp-iOS/GymApp/UI/Screens/ActiveWorkoutView.swift",
  "ios/GymApp-iOS/GymApp/UI/Screens/ExercisesView.swift",
  "ios/GymApp-iOS/GymApp/UI/Screens/PostWorkoutSummaryView.swift",
  "ios/GymApp-iOS/GymApp/UI/Components/WorkoutDashboardComponents.swift",
  "ios/GymApp-iOS/GymApp/Services/ExportService.swift"
].map(async path => [path, await readFile(path, "utf8")])));

test("visible date contract requires weekday without changing relative or timestamp labels", () => {
  assert.equal(contract.productVersion, "3.1.1");
  assert.deepEqual(contract.clients, ["android", "ios", "pwa"]);
  assert.equal(contract.visibleCalendarDate.includeLocalizedWeekday, true);
  assert.deepEqual(contract.visibleCalendarDate.supportedLanguages, ["en", "uk", "ru"]);
  assert.deepEqual(contract.visibleCalendarDate.excludedSurfaces, [
    "todayAndYesterdayLabels",
    "monthOnlySelectors",
    "timeOnlyLabels",
    "durationsAndTimers",
    "statusTimestamps",
    "calendarCellsWithAnAlreadyVisibleWeekdayHeader"
  ]);
});

test("native date helpers expose compact and expanded weekday styles", () => {
  // formatDate is the one visible workout date and delegates to the short weekday formatter (year only when not current).
  assert.match(androidDates, /\): String = formatShortDate\(timestamp, locale, zoneId, now\)/);
  assert.match(androidDates, /formatter\("EEEE, d MMMM yyyy", locale\)/);
  assert.match(iosDates, /weekday\(date == \.long \? \.wide : \.abbreviated\)/);
  assert.match(iosDates, /func gymFormattedTimestamp\(/);
});

test("native visible date surfaces use weekday formatters and preserve explicit exclusions", () => {
  const source = path => nativeDateSurfaces[path];

  assert.match(source("app/src/main/java/com/example/gymapp/ui/screens/WorkoutDetailScreen.kt"), /DateTimeUtils\.formatLongDate/);
  // Post-workout summary (Package B): the hero date line uses the shared short weekday/date
  // formatter, and the duration is a hero numeral formatted with the shared compact duration,
  // mirroring iOS gymShortDate + gymCompactDuration.
  assert.match(source("app/src/main/java/com/example/gymapp/ui/screens/PostWorkoutSummaryScreen.kt"), /DateTimeUtils\.formatShortDate/);
  assert.match(source("app/src/main/java/com/example/gymapp/ui/screens/PostWorkoutSummaryScreen.kt"), /DateTimeUtils\.formatCompactDuration/);
  for (const path of [
    "app/src/main/java/com/example/gymapp/ui/screens/AddWorkoutScreen.kt",
    "app/src/main/java/com/example/gymapp/ui/screens/FriendWorkoutPickerSheet.kt",
    "app/src/main/java/com/example/gymapp/ui/screens/PersistedDeleteConfirmationDialogs.kt",
    "app/src/main/java/com/example/gymapp/ui/screens/ExerciseProgressScreen.kt"
  ]) {
    assert.match(source(path), /DateTimeUtils\.formatDate/);
  }
  assert.match(
    source("app/src/main/java/com/example/gymapp/ui/screens/ActiveWorkoutScreen.kt"),
    /TimeOfDayFormat\.formatTime\(timestamp, locale, is24Hour, zoneId\)/
  );
  assert.match(
    source("app/src/main/java/com/example/gymapp/util/TimeOfDayFormat.kt"),
    /is24Hour -> "HH:mm"[\s\S]*else -> "h:mm a"/
  );
  assert.doesNotMatch(
    source("app/src/main/java/com/example/gymapp/ui/screens/ActiveWorkoutScreen.kt"),
    /DateTimeUtils\.formatDate\(uiState\.startedAt/
  );
  assert.match(source("app/src/main/java/com/example/gymapp/ui/screens/ExerciseListScreen.kt"), /DateTimeUtils\.formatDate\(sessionTimestamp, locale\)/);
  // D9: every Android time of day goes through TimeOfDayFormat (system 12/24 h, app-locale words).
  assert.match(source("app/src/main/java/com/example/gymapp/ui/screens/ExerciseListScreen.kt"), /TimeOfDayFormat\.formatTime\(sessionTimestamp, locale, is24Hour\)/);
  assert.match(source("app/src/main/java/com/example/gymapp/ui/screens/ExerciseListScreen.kt"), /TimeOfDayFormat\.formatDateTime\(/);
  assert.match(source("app/src/main/java/com/example/gymapp/ui/screens/AccountSettingsSheet.kt"), /TimeOfDayFormat\.formatDateTime\(/);
  assert.match(source("app/src/main/java/com/example/gymapp/util/TimeOfDayFormat.kt"), /is24Hour\(Context\)|DateFormat\.is24HourFormat\(context\)/);
  assert.match(source("app/src/main/java/com/example/gymapp/ui/viewmodel/ExerciseProgressViewModel.kt"), /DateTimeUtils\.formatChartAxisDate\(point\.sessionDate, locale, zoneId\)/);
  assert.doesNotMatch(source("app/src/main/java/com/example/gymapp/ui/viewmodel/ExerciseProgressViewModel.kt"), /EEEEE/);
  assert.doesNotMatch(source("app/src/main/java/com/example/gymapp/ui/screens/AccountSettingsSheet.kt"), /DateFormat\.getDateTimeInstance/);

  assert.match(source("ios/GymApp-iOS/GymApp/UI/Screens/ProgressView.swift"), /gymFormattedDate\(/);
  // Exercise history rows are grouped by workout and use the weekday-aware short date + time
  // formatter ("EEE d MMM", see gymShortDate) shared with the Android history rows.
  assert.match(source("ios/GymApp-iOS/GymApp/UI/Screens/ExercisesView.swift"), /gymShortDateTime\(/);
  // DESIGN.md "Post-workout summary": the hero subtitle now uses the shared
  // short weekday/date formatter (same one workout-detail's hero uses)
  // instead of the long-form gymFormattedDate.
  assert.match(
    source("ios/GymApp-iOS/GymApp/UI/Screens/PostWorkoutSummaryView.swift"),
    /gymShortDate\(/
  );
  assert.match(source("ios/GymApp-iOS/GymApp/UI/Screens/AddWorkoutView.swift"), /gymFormattedWeekday\(date\)/);
  assert.match(source("ios/GymApp-iOS/GymApp/UI/Screens/WorkoutDetailView.swift"), /gymFormattedWeekday\(date\)/);
  assert.match(source("ios/GymApp-iOS/GymApp/UI/Screens/LeaderboardView.swift"), /\.weekday\(\.abbreviated\)/);
  // Progress chart x-axis labels: "MMM d" style (no narrow weekday) in the in-app language.
  const iosProgressSource = source("ios/GymApp-iOS/GymApp/UI/Screens/ProgressView.swift");
  assert.match(iosProgressSource, /AxisValueLabel\(format: \.dateTime\.month\(\.abbreviated\)\.day\(\)\)/);
  assert.doesNotMatch(iosProgressSource, /\.weekday\(\.narrow\)\.day\(\)/);
  assert.match(iosProgressSource, /\.frame\(minHeight: 210\)\s*\.environment\(\\\.locale, locale\)/);
  assert.match(source("ios/GymApp-iOS/GymApp/UI/Screens/AccountSettingsView.swift"), /gymFormattedTimestamp\(/);
  assert.match(source("ios/GymApp-iOS/GymApp/Services/ExportService.swift"), /gymFormattedTimestamp\(/);
  // DESIGN.md "Active workout": the hero no longer shows a "Started at"
  // clock-time readout (only elapsed + completed, see the active-workout
  // hero parity test), so the shortened-time formatter it used is gone too.
  assert.doesNotMatch(source("ios/GymApp-iOS/GymApp/UI/Screens/ActiveWorkoutView.swift"), /date: \.omitted, time: \.shortened/);
  assert.match(source("ios/GymApp-iOS/GymApp/UI/Components/WorkoutDashboardComponents.swift"), /gymFormattedDateWithoutWeekday\(/);
});

test("Today hero has the same ordered concise metrics on both native clients", () => {
  assert.deepEqual(contract.todayHero.metricOrder, [
    "totalWorkouts", "weekStreak", "totalVolume"
  ]);
  assert.equal(contract.todayHero.layout.columns, 3);
  assert.equal(contract.todayHero.source.completedCanonicalHistoryOnly, true);
  assert.equal(contract.todayHero.source.activeDraftCounted, false);
  assert.equal(contract.todayHero.totalVolume.maximumDisplayValue, 1_000_000_000_000_000);

  for (const label of Object.values(contract.todayHero.labels)) {
    assert.ok(androidEnglish.includes(label.en));
    assert.ok(androidUkrainian.includes(label.uk));
    assert.ok(androidRussian.includes(label.ru));
    assert.match(iosToday, new RegExp(label.en.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")));
    assert.match(iosToday, new RegExp(label.uk.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")));
    assert.match(iosToday, new RegExp(label.ru.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")));
  }

  assert.match(androidEnglish, /<string name="focus_lens_week_streak">Week streak<\/string>/);
  assert.match(androidUkrainian, /<string name="focus_lens_week_streak">Серія тижнів<\/string>/);
  assert.match(androidRussian, /<string name="focus_lens_week_streak">Серия недель<\/string>/);

  assert.match(androidToday, /TodayHeroMetricsRow\(/);
  assert.match(iosToday, /todayHeroMetricsRow/);
  assert.doesNotMatch(androidToday, /focus_lens_active_workout_supporting/);
  assert.match(androidViewModel, /sessions = allSessions/);
  assert.match(androidWorkoutDao, /HAVING COUNT\(se\.id\) > 0/);
  assert.match(iosToday, /let sessions = store\.workoutSummaries/);
  assert.match(
    iosToday,
    /heroMetrics: TodayHeroMetrics\(\s*sessions: sessions/
  );
  assert.match(iosWorkoutStore, /\.filter \{ \$0\.setCount > 0 \}/);
  assert.match(androidViewModel, /MAX_TODAY_HERO_VOLUME = 1_000_000_000_000_000\.0/);
  assert.match(iosToday, /maximumTodayHeroVolume = 1_000_000_000_000_000\.0/);
});

test("Today completion and unified training history have one local-calendar contract", async () => {
  assert.deepEqual(contract.todayState.precedence, [
    "activeWorkout", "completedToday", "restOrRecovery", "recommendedPlan"
  ]);
  assert.equal(
    contract.todayState.completedTodaySource,
    "completedCanonicalHistoryInCurrentLocalCalendarDay"
  );
  assert.deepEqual(contract.todayState.completedTodaySuppresses, [
    "recoveryCard", "trainAnyway", "recommendedPlanActions"
  ]);
  assert.deepEqual(contract.todayState.completedTodayActionsInOrder, ["createAnotherWorkout"]);
  assert.deepEqual(contract.todayState.retainedDraftActionOverride, {
    actionsInOrder: ["continuePlan", "cancelPlan"],
    createAnotherWorkoutSuppressed: true,
    opensSameAccountRetainedDraft: true,
    cancelPlanVisibleWithoutOverflow: true,
    cancelPlanRequiresConfirmation: true,
    cancelPlanRemoves: ["sameAccountRetainedDraft", "selectedLiveRecipient"],
    cancelPlanPreserves: ["completedWorkoutHistory", "activeWorkout"]
  });
  assert.deepEqual(contract.trainingHistory.periodsInOrder, ["week", "month"]);
  assert.equal(contract.trainingHistory.defaultPeriod, "week");
  assert.equal(contract.trainingHistory.singleSurface, true);
  assert.equal(contract.trainingHistory.oneWorkoutListFilteredToSelectedPeriod, true);
  assert.equal(contract.trainingHistory.week.calendar, "localMondayStartSevenDayWeek");
  assert.equal(contract.trainingHistory.week.dayMarkers, 7);
  assert.equal(
    contract.trainingHistory.week.headerMetric,
    "completedTrainingDaysVsProfileTarget"
  );
  assert.equal(contract.trainingHistory.month.calendar, "localMondayFirstMonthGrid");
  assert.equal(contract.trainingHistory.month.headerMetric, "completedTrainingDays");
  assert.deepEqual(contract.trainingHistory.metricsInOrder, [
    "completedWorkouts", "trainingMinutes", "totalVolume"
  ]);
  assert.equal(
    contract.trainingHistory.metricValueStyle,
    "localizedWholeNumberWithoutRepeatedUnitSuffix"
  );
  // Today and the home-screen widget share the completed title.
  const iosSharedText = await readFile("ios/GymApp-iOS/GymAppShared/HomeWidgetSnapshot.swift", "utf8");
  assert.match(iosToday, /Text\(HomeWidgetText\.workoutComplete\(languageCode\)\)/);
  for (const copy of [
    contract.todayState.completedTodayCopy.title,
    contract.todayState.completedTodayCopy.body,
    ...Object.values(contract.trainingHistory.labels)
  ]) {
    // Android dropped the filler sentence and shows lowercase plural unit labels under the numbers
    // (shared/today-presentation-v1.json); the completed title is still shared verbatim.
    if (copy === contract.todayState.completedTodayCopy.title) {
      assert.ok(androidEnglish.includes(copy.en), `Android EN is missing ${copy.en}`);
      assert.ok(androidUkrainian.includes(copy.uk), `Android UK is missing ${copy.uk}`);
      assert.ok(androidRussian.includes(copy.ru), `Android RU is missing ${copy.ru}`);
      assert.ok(iosSharedText.includes(copy.en), `iOS EN is missing ${copy.en}`);
      assert.ok(iosSharedText.includes(copy.uk), `iOS UK is missing ${copy.uk}`);
      assert.ok(iosSharedText.includes(copy.ru), `iOS RU is missing ${copy.ru}`);
    }
    assert.ok(pwaApp.includes(copy.en), `PWA EN is missing ${copy.en}`);
    assert.ok(pwaApp.includes(copy.uk), `PWA UK is missing ${copy.uk}`);
    assert.ok(pwaApp.includes(copy.ru), `PWA RU is missing ${copy.ru}`);
  }
  for (const source of [androidEnglish, androidUkrainian, androidRussian]) {
    assert.doesNotMatch(source, /name="today_workout_completed_supporting"/);
    // Label-only plurals (the number is drawn separately); RU/UK carry the lint marker for that.
    assert.match(source, /<plurals name="today_stat_workouts_label"(?: tools:ignore="ImpliedQuantity")?>/);
    assert.match(source, /<plurals name="today_stat_minutes_label"(?: tools:ignore="ImpliedQuantity")?>/);
    assert.match(source, /<string-array name="weekday_short_labels">/);
  }
  assert.match(androidToday, /R\.plurals\.today_stat_workouts_label/);
  assert.match(androidToday, /R\.array\.weekday_short_labels/);
  assert.equal(
    contract.trainingHistory.trainingMinutes.fallbackEstimatePerSession,
    "min(90,max(10,exerciseCount*3+setCount*2))"
  );
  assert.equal(contract.trainingHistory.trainingMinutes.minimumPerSession, 10);
  assert.equal(contract.trainingHistory.trainingMinutes.maximumPerSession, 90);
});

test("PWA date and Today helpers implement the shared localized, history-only contract", () => {
  assert.match(pwaApp, /const DEFAULT_CALENDAR_DATE_OPTIONS = Object\.freeze\(\{[\s\S]*weekday: "short"/);
  assert.match(pwaApp, /function socialDayLabel\(day\)[\s\S]*weekday: "short"[\s\S]*timeZone: "UTC"/);
  assert.match(pwaApp, /function fmtChartAxisDate\(value\)[\s\S]{0,120}day: "numeric", month: "short"/);
  assert.doesNotMatch(pwaApp, /weekday: "narrow", day: "numeric"/);
  assert.match(pwaApp, /workout-date-weekday[^\n]+fmtDate\(draft\.startedAt, \{ weekday: "long" \}\)/);
  assert.match(pwaApp, /function todayPlanDashboardMetrics\(\)[\s\S]*session\.sets\.length > 0[\s\S]*totalWorkouts:[\s\S]*weeklyStreak:[\s\S]*totalVolume:/);
  assert.match(pwaApp, /function boundedTodayMetric\(value, maximum\)[\s\S]*Number\.isFinite\(numeric\)/);
  assert.match(pwaApp, /function formatTodayMetric\(value, compact = true\)[\s\S]*notation: "compact"[\s\S]*maximumFractionDigits: 1/);

  for (const label of Object.values(contract.todayHero.labels)) {
    assert.ok(pwaApp.includes(label.en));
    assert.ok(pwaApp.includes(label.uk));
    assert.ok(pwaRussian.includes(label.ru));
  }

  const rhythm = pwaApp.indexOf("function focusLensCard(sessions)");
  const metrics = pwaApp.indexOf("${hasRetainedDraft ? retainedDraftMetricsMarkup(workoutDraft) : launch ? smartPlanMetricsMarkup(launch.plan) : \"\"}", rhythm);
  const actions = pwaApp.indexOf("focus-lens-actions plan-actions", metrics);
  assert.ok(rhythm >= 0 && rhythm < metrics && metrics < actions);
  assert.match(pwaStyles, /\.focus-lens-plan-metrics \{[\s\S]*grid-template-columns: repeat\(3, minmax\(0, 1fr\)\)/);
  assert.match(pwaStyles, /\.focus-lens-plan-metrics strong \{[\s\S]*white-space: nowrap/);
  assert.match(pwaStyles, /\.focus-lens-plan-metrics span \{[\s\S]*-webkit-line-clamp: 2/);

  assert.deepEqual(contract.pwaReleaseCoupling, {
    appBundle: "app.v151.js",
    styleBundle: "styles.v121.css",
    russianBundle: "russian-text.v94.js",
    liveWorkoutBundle: "live-workout.v3.js",
    serviceWorkerCache: "gym-pwa-v203"
  });
  assert.match(pwaIndex, /src="\.\/app\.v151\.js"/);
  assert.match(pwaIndex, /href="\.\/styles\.v121\.css"/);
  assert.match(pwaIndex, /src="\.\/russian-text\.v94\.js"/);
  assert.match(pwaIndex, /src="\.\/live-workout\.v3\.js"/);
  assert.match(pwaServiceWorker, /CACHE_VERSION = "v203"/);
  assert.match(pwaServiceWorker, /"\.\/app\.v151\.js"/);
  assert.match(pwaServiceWorker, /"\.\/styles\.v121\.css"/);
  assert.match(pwaServiceWorker, /"\.\/russian-text\.v94\.js"/);
  assert.match(pwaServiceWorker, /"\.\/live-workout\.v3\.js"/);
  assert.equal(pwaAppBundle, pwaApp);
  assert.equal(pwaStyleBundle, pwaStyles);
  assert.equal(pwaRussianBundle, pwaRussian);
  assert.equal(pwaLiveWorkoutBundle, pwaLiveWorkout);
});
