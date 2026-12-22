import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const [
  contractSource,
  androidWorkouts,
  androidEditor,
  androidProfile,
  androidEditorViewModel,
  androidWorkoutListViewModel,
  androidTrainingExperience,
  androidNavigation,
  androidDestinations,
  androidActive,
  androidRepository,
  androidDataLimits,
  androidLaunchPlan,
  androidSharedWorkout,
  androidGarminSyncSecurity,
  androidWeightInput,
  androidEnglish,
  androidUkrainian,
  androidRussian,
  iosWorkouts,
  iosEditor,
  iosProfile,
  iosEditorComponents,
  iosRoot,
  iosActive,
  iosTrainingGuidance,
  iosSharedWorkout,
  iosGarminCloud,
  iosActiveStore,
  iosLocalizationSource,
  iosCoreParityTests,
  pwaSource,
  rootHtml,
  sharedWorkoutHtml,
  sharedWorkoutScript
] = await Promise.all([
  readFile("shared/workout-plan-editing-v1.json", "utf8"),
  readFile("app/src/main/java/com/example/gymapp/ui/screens/WorkoutListScreen.kt", "utf8"),
  readFile("app/src/main/java/com/example/gymapp/ui/screens/AddWorkoutScreen.kt", "utf8"),
  readFile("app/src/main/java/com/example/gymapp/ui/screens/ProfileScreen.kt", "utf8"),
  readFile("app/src/main/java/com/example/gymapp/ui/viewmodel/AddWorkoutViewModel.kt", "utf8"),
  readFile("app/src/main/java/com/example/gymapp/ui/viewmodel/WorkoutListViewModel.kt", "utf8"),
  readFile("app/src/main/java/com/example/gymapp/data/repository/TrainingExperience.kt", "utf8"),
  readFile("app/src/main/java/com/example/gymapp/navigation/GymNavGraph.kt", "utf8"),
  readFile("app/src/main/java/com/example/gymapp/navigation/AppDestination.kt", "utf8"),
  readFile("app/src/main/java/com/example/gymapp/ui/screens/ActiveWorkoutScreen.kt", "utf8"),
  readFile("app/src/main/java/com/example/gymapp/data/repository/GymRepository.kt", "utf8"),
  readFile("app/src/main/java/com/example/gymapp/data/repository/WorkoutDataLimits.kt", "utf8"),
  readFile("app/src/main/java/com/example/gymapp/data/repository/SmartWorkoutLaunchPlan.kt", "utf8"),
  readFile("app/src/main/java/com/example/gymapp/data/repository/SharedWorkoutLink.kt", "utf8"),
  readFile("app/src/main/java/com/example/gymapp/garmin/GarminSyncSecurity.kt", "utf8"),
  readFile("app/src/main/java/com/example/gymapp/util/WeightInputParser.kt", "utf8"),
  readFile("app/src/main/res/values/strings.xml", "utf8"),
  readFile("app/src/main/res/values-uk/strings.xml", "utf8"),
  readFile("app/src/main/res/values-ru/strings.xml", "utf8"),
  readFile("ios/GymApp-iOS/GymApp/UI/Screens/WorkoutsView.swift", "utf8"),
  readFile("ios/GymApp-iOS/GymApp/UI/Screens/AddWorkoutView.swift", "utf8"),
  readFile("ios/GymApp-iOS/GymApp/UI/Screens/ProfileView.swift", "utf8"),
  readFile("ios/GymApp-iOS/GymApp/UI/Components/WorkoutEditorComponents.swift", "utf8"),
  readFile("ios/GymApp-iOS/GymApp/App/AppRootView.swift", "utf8"),
  readFile("ios/GymApp-iOS/GymApp/UI/Screens/ActiveWorkoutView.swift", "utf8"),
  readFile("ios/GymApp-iOS/GymApp/Domain/TrainingGuidance.swift", "utf8"),
  readFile("ios/GymApp-iOS/GymApp/Domain/SharedWorkoutLink.swift", "utf8"),
  readFile("ios/GymApp-iOS/GymApp/Services/GarminCloudService.swift", "utf8"),
  readFile("ios/GymApp-iOS/GymApp/Data/ActiveWorkoutStore.swift", "utf8"),
  readFile("ios/GymApp-iOS/GymApp/Resources/Localizable.xcstrings", "utf8"),
  readFile("ios/GymApp-iOS/GymAppTests/CoreParityTests.swift", "utf8"),
  readFile("pwa/app.js", "utf8"),
  readFile("pwa/index.html", "utf8"),
  readFile("pwa/workout/index.html", "utf8"),
  readFile("pwa/workout/landing.v4.js", "utf8")
]);

const contract = JSON.parse(contractSource);
const iosLocalization = JSON.parse(iosLocalizationSource);

function assertOrdered(source, markers, label) {
  let previous = -1;
  for (const marker of markers) {
    const current = source.indexOf(marker);
    assert.notEqual(current, -1, `${label} is missing ${marker}`);
    assert.ok(current > previous, `${label} must place ${marker} after the prior surface`);
    previous = current;
  }
}

function functionBody(source, signature) {
  const start = source.indexOf(signature);
  assert.notEqual(start, -1, `Missing function ${signature}`);
  const nextFunction = source.indexOf("\n    private func ", start + signature.length);
  const nextProperty = source.indexOf("\n    private var ", start + signature.length);
  const boundaries = [nextFunction, nextProperty].filter(index => index > start);
  const end = boundaries.length ? Math.min(...boundaries) : source.length;
  return source.slice(start, end);
}

function iosTranslation(key, locale) {
  return iosLocalization.strings[key]?.localizations?.[locale]?.stringUnit?.value;
}

test("workout-plan editing v1 defines one exact three-client flow", () => {
  assert.equal(contract.schemaVersion, 1);
  assert.equal(contract.productVersion, "3.1.1");
  assert.deepEqual(contract.scope, {
    fullEditors: ["android", "ios", "browser"],
    browser: "full-workout-client"
  });
  assert.deepEqual(contract.locales.order, ["en", "uk", "ru"]);
  assert.deepEqual(contract.locales.copy.todayEditPlan, {
    en: "Edit plan",
    uk: "Редагувати план",
    ru: "Редактировать план"
  });
  assert.deepEqual(contract.locales.copy.todayStartPlan, {
    en: "Start plan",
    uk: "Почати план",
    ru: "Начать план"
  });
  assert.deepEqual(contract.locales.copy.todayCreateManually, {
    en: "Create manually",
    uk: "Створити вручну",
    ru: "Создать вручную"
  });
  assert.deepEqual(contract.locales.copy.todayContinuePlan, {
    en: "Continue plan",
    uk: "Продовжити план",
    ru: "Продолжить план"
  });
  assert.deepEqual(contract.locales.copy.editorTitle, {
    en: "Workout plan",
    uk: "План тренування",
    ru: "План тренировки"
  });
  assert.deepEqual(contract.locales.copy.startWorkout, {
    en: "Start workout",
    uk: "Почати тренування",
    ru: "Начать тренировку"
  });
  assert.deepEqual(contract.locales.copy.continueWorkout, {
    en: "Continue workout",
    uk: "Продовжити тренування",
    ru: "Продолжить тренировку"
  });
  assert.deepEqual(contract.locales.copy.syncPlanToGarmin, {
    en: "Sync plan to Garmin",
    uk: "Синхронізувати план із Garmin",
    ru: "Синхронизировать план с Garmin"
  });
  assert.deepEqual(contract.locales.copy.clearPlan, {
    en: "Clear plan",
    uk: "Очистити план",
    ru: "Очистить план"
  });
  assert.deepEqual(contract.locales.copy.clearPlanTitle, {
    en: "Clear workout plan?",
    uk: "Очистити план тренування?",
    ru: "Очистить план тренировки?"
  });
  assert.deepEqual(contract.locales.copy.clearPlanMessage, {
    en: "All exercises and sets will be removed.",
    uk: "Усі вправи й підходи буде видалено.",
    ru: "Все упражнения и подходы будут удалены."
  });
  assert.deepEqual(contract.locales.copy.keepPlan, {
    en: "Keep plan",
    uk: "Залишити план",
    ru: "Оставить план"
  });
  assert.deepEqual(contract.locales.copy.smartCoachTitle, {
    en: "Smart Coach",
    uk: "Розумний тренер",
    ru: "Умный тренер"
  });
  assert.deepEqual(contract.locales.copy.addExercise, {
    en: "Add exercise",
    uk: "Додати вправу",
    ru: "Добавить упражнение"
  });
  assert.deepEqual(contract.locales.copy.buildSmartWorkout, {
    en: "Build smart workout",
    uk: "Створити розумне тренування",
    ru: "Создать умную тренировку"
  });
  assert.deepEqual(contract.todayRecommended, {
    actionsInOrder: ["startPlan", "editPlan", "createManually"],
    retainedDraftPrecedence: {
      appliesToStates: [
        "recommendedPlan", "restOrRecovery", "completedToday", "firstWorkoutActivation"
      ],
      actionsInOrder: ["continuePlan", "cancelPlan"],
      opens: "sameAccountRetainedPlanEditorState",
      mayReplaceDraft: false,
      mayCreateActiveWorkout: false,
      requiresExplicitDiscardBeforeAnotherPlan: true
    },
    startPlanProminence: "primary",
    editPlanProminence: "secondary",
    createManuallyProminence: "tertiary",
    bothUseSameValidatedLaunchSnapshot: true,
    startPlanOpensEditor: false,
    oneTimeClaimCommitsBeforeActiveWorkoutWrite: true,
    claimedSnapshotMayRetryAfterActiveWriteFailure: false,
    freshSnapshotMayRetryAfterActiveWriteFailure: true,
    startPlanCreatesActiveWorkoutAtomically: true,
    alreadyActiveResultIsSuccess: false,
    startPlanCreatesCompletedHistory: false,
    startPlanSyncsGarmin: false,
    startPlanSharesPlan: false,
    failureLeavesTodayActionable: true
  });
  assert.deepEqual(contract.screenOrder, [
    "coachSettings",
    "smartCoach",
    "editableExercisesAndSets",
    "startWorkout",
    "secondaryOptions"
  ]);
  assert.deepEqual(contract.coachSettings, {
    storage: "accountProfile",
    persistence: "immediate",
    editingSurface: "workoutPlan.coachSettings",
    profileSurfaceEditable: false,
    sameSingleSurfaceAcrossFullClients: true,
    countsAsPlanDraftMutation: false,
    discardPlanChangesEffect: "preserved"
  });
  assert.deepEqual(contract.editableOperations, [
    "addExercise",
    "removeExercise",
    "replaceExercise",
    "addSet",
    "removeSet",
    "editWeight",
    "editReps",
    "regenerateSmartTargets",
    "copyPreviousWorkoutIntoDraft"
  ]);
  assert.equal(contract.draftRules.storageBeforeStart, "account-bound-local-navigation-draft");
  assert.deepEqual(contract.draftRules.survives, [
    "openHistoryAndReturn",
    "switchBetweenAppTabsAndReturn",
    "browserBackForwardAndReload"
  ]);
  assert.deepEqual(contract.draftRules.clearedBy, [
    "explicitDiscard",
    "successfulWorkoutStart",
    "successfulLivePlanFreeze",
    "accountSwitchOrLogout"
  ]);
  assert.deepEqual(contract.draftRules.mustNotBeClearedBy, [
    "openHistory",
    "ordinaryBackNavigation",
    "renderOrRouteRefresh",
    "failedWorkoutStart",
    "failedLiveInvitation",
    "privacyPreservingUnavailableLiveResponse"
  ]);
  assert.equal(contract.draftRules.accountAndSessionBound, true);
  assert.equal(contract.draftRules.cloudSync, "none");
  assert.equal(contract.draftRules.bounds.malformedOrOversizedStoredDraft, "discardDraftOnlyFailClosed");
  assert.equal(contract.draftRules.savePlanActionVisible, false);
  assert.equal(contract.draftRules.initialHydrationIsDirty, false);
  assert.equal(contract.draftRules.navigationBackPreservesDraft, true);
  assert.equal(contract.draftRules.explicitDiscardRequiresConfirmation, true);
  assert.equal(contract.draftRules.dirtyGestureDismissAllowed, false);
  assert.equal(contract.draftRules.sourceHistoryMutation, "none");
  assert.deepEqual(contract.clearPlan, {
    scope: "planEditorOnly",
    placement: "editableExercisesAndSets",
    visibleWhen: "draftIsNonempty",
    requiresConfirmation: true,
    emptyRepresentation: "zeroExerciseDrafts",
    clearInOneLocalEditorMutation: [
      "exerciseDraftsAndSets",
      "generatedSmartPlan",
      "smartGeneratedDraftIds",
      "smartPlanStaleFlag",
      "replacementOrAlternativePicker",
      "garminDraftSubmission",
      "garminSyncResultAndError",
      "validationErrorsBoundToRemovedDraft"
    ],
    preserve: [
      "trainingProfile",
      "selectedSmartEffort",
      "workoutDate",
      "note",
      "workoutHistory",
      "activeWorkout",
      "accountSession",
      "garminDeviceBinding"
    ],
    networkCalls: [],
    historyMutation: "none",
    activeWorkoutMutation: "none",
    accountMutation: "none",
    garminRemoteMutation: "none",
    lateGarminResultMayRestoreClearedState: false,
    resultIsDirty: true,
    emptyStateActionsInOrder: ["addExercise"],
    startShareAndGarminActionsEnabledWhenEmpty: false
  });
  assert.deepEqual(contract.setValueSemantics, {
    weightUnit: "kg",
    unknownRecommendedWeightMaterializesAs: 0,
    zeroWeightIsValid: true,
    textualWeightBlankIsInvalidAtActionBoundary: true,
    weightMustBeFinite: true,
    minimumWeightInclusive: 0,
    maximumWeightInclusive: 1_000_000,
    minimumRepsInclusive: 1,
    maximumRepsInclusive: 10_000,
    sameMeaningRequiredAcross: [
      "editor",
      "todayDirectStart",
      "activeWorkoutDraft",
      "sharedWorkoutPayload",
      "garminPlanPayload"
    ]
  });
  assert.equal(contract.garmin.action, "syncCurrentEditedDraft");
  assert.equal(contract.garmin.idempotency, "stableRequestIdPerExactDraftRevision");
  assert.equal(contract.garmin.requestIdRotatesAfterDraftMutation, true);
  assert.equal(contract.garmin.createsActiveWorkout, false);
  assert.equal(contract.garmin.createsCompletedHistory, false);
  assert.deepEqual(contract.activeWorkoutException, {
    todayAction: "continueWorkout",
    editPlanEntryVisible: false,
    secondActiveWorkoutAllowed: false,
    sharedLivePlanRemainsFrozen: true
  });
  assert.deepEqual(contract.launchSecurity, {
    accountBound: true,
    profileCatalogAndHistoryBound: true,
    maximumAgeMilliseconds: 300000,
    futureSkewMilliseconds: 60000,
    oneTimeUse: true,
    claimLifetime: {
      android: "processRestorableSavedState",
      ios: "rootLocalNonRestorableSeedIdentity"
    },
    rawJsonPlanInNavigationArgument: false,
    navigationHandoff: {
      android: "boundedValidatedOpaqueLaunchToken",
      androidMaximumTokenCharacters: 12000,
      ios: "rootLocalValidatedSeedObject"
    }
  });

  assert.deepEqual(
    contract.transitions.map(({ from, action, to }) => [from, action, to]),
    [
      ["todayAnyStateWithRetainedDraft", "continuePlan", "samePlanEditorState"],
      ["todayAnyStateWithRetainedDraft", "cancelPlan", "confirmationRequired"],
      ["confirmationRequired", "confirmCancelPlan", "todayWithoutRetainedDraft"],
      ["todayRecommended", "startPlan", "activeWorkout"],
      ["todayRecommended", "editPlan", "planEditorClean"],
      ["todayRecommended", "createManually", "planEditorEmptyClean"],
      ["planEditorCleanOrDirty", "navigateToHistory", "historyWithDraftRetained"],
      ["historyWithDraftRetained", "returnToEditor", "samePlanEditorState"],
      ["planEditorClean", "editDraft", "planEditorDirty"],
      ["planEditorDirty", "explicitDiscard", "discardDraftConfirmation"],
      ["discardDraftConfirmation", "keepDraft", "planEditorDirty"],
      ["discardDraftConfirmation", "discardChanges", "todayRecommended"],
      ["planEditorCleanOrDirty", "startWorkout", "activeWorkout"],
      ["planEditorCleanOrDirty", "syncPlanToGarmin", "samePlanEditorState"],
      ["planEditorNonempty", "clearPlan", "clearPlanConfirmation"],
      ["clearPlanConfirmation", "keepPlan", "samePlanEditorState"],
      ["clearPlanConfirmation", "clearPlan", "planEditorEmptyDirty"],
      ["todayWithActiveWorkout", "continueWorkout", "activeWorkout"]
    ]
  );
});

test("Coach settings use one account-profile editor and are not duplicated in Profile", () => {
  assert.equal(contract.coachSettings.editingSurface, "workoutPlan.coachSettings");
  assert.equal(contract.coachSettings.profileSurfaceEditable, false);
  assert.equal(contract.coachSettings.sameSingleSurfaceAcrossFullClients, true);

  // Android and PWA follow the same DESIGN.md rule: a summary row at the top
  // of the Smart coach card opens the single Training settings editor.
  assert.match(androidEditor, /TrainingSettingsSummaryRow\(/);
  assert.match(androidEditor, /TrainingSettingsSheet\(/);
  assert.doesNotMatch(androidEditor, /TrainingProfilePanel\(/);
  // DESIGN.md "Workout plan editor": "Coach settings summary row sits at
  // the top of the single 'Smart coach' card; no separate 'Coach setup'
  // card." — the former standalone profilePanel merged into
  // smartCoachPanel's TrainingSettingsSummaryRow, which opens the single
  // account-profile Training settings editor rather than editing inline.
  assert.match(iosEditor, /private var smartCoachPanel: some View/);
  assert.match(iosEditor, /TrainingSettingsSummaryRow\(/);
  assert.match(iosEditor, /TrainingSettingsSheet\(profile: \$profile\)/);
  assert.match(iosEditor, /TrainingProfileStore\(\)/);
  assert.match(pwaSource, /smart-coach-panel[^`]*\$\{trainingSettingsSummaryMarkup\(\)\}/);
  assert.doesNotMatch(pwaSource, /\$\{trainingProfilePanel\(\)\}/);

  assert.doesNotMatch(androidProfile, /TrainingProfilePanel|TrainingProfileManager|training_profile/);
  // DESIGN.md "Profile": Profile → Training settings IS the one editor
  // (row in settingsGroup opens the real TrainingSettingsView), so
  // ProfileView legitimately loads/saves via TrainingProfileStore; it must
  // not duplicate the picker UI itself (no inline Goal/Split/Calories
  // pickers of its own outside the TrainingSettingsView sheet it presents).
  assert.match(iosProfile, /TrainingProfileStore\(\)/);
  assert.match(iosProfile, /TrainingSettingsView\(profile: \$trainingProfile\)/);
  const iosProfileSettingsGroupStart = iosProfile.indexOf("private var settingsGroup: some View");
  const iosProfileSettingsGroupEnd = iosProfile.indexOf(
    "\n    private var",
    iosProfileSettingsGroupStart + 1
  );
  assert.ok(iosProfileSettingsGroupStart >= 0 && iosProfileSettingsGroupEnd > iosProfileSettingsGroupStart);
  assert.doesNotMatch(
    iosProfile.slice(iosProfileSettingsGroupStart, iosProfileSettingsGroupEnd),
    /optionSection|LazyVGrid/
  );

  const pwaProfileStart = pwaSource.indexOf("function friendsProfileScreen()");
  const pwaProfileEnd = pwaSource.indexOf("\nfunction ", pwaProfileStart + 1);
  assert.ok(pwaProfileStart >= 0 && pwaProfileEnd > pwaProfileStart);
  const pwaProfile = pwaSource.slice(pwaProfileStart, pwaProfileEnd);
  assert.doesNotMatch(pwaProfile, /trainingProfilePanel|data-profile-field/);
});

test("Android exposes direct Start plan plus Edit plan and the canonical editor order", () => {
  assert.match(androidEnglish, /<string name="(?:today|activation)_start_plan">Start<\/string>/);
  assert.match(androidUkrainian, /<string name="(?:today|activation)_start_plan">Почати<\/string>/);
  assert.match(androidRussian, /<string name="(?:today|activation)_start_plan">Начать<\/string>/);
  assert.match(androidEnglish, /<string name="today_edit_plan">Edit plan<\/string>/);
  assert.match(androidUkrainian, /<string name="today_edit_plan">Редагувати план<\/string>/);
  assert.match(androidRussian, /<string name="today_edit_plan">Редактировать план<\/string>/);
  assert.match(androidEnglish, /<string name="title_workout_plan">Workout plan<\/string>/);
  assert.match(androidUkrainian, /<string name="title_workout_plan">План тренування<\/string>/);
  assert.match(androidRussian, /<string name="title_workout_plan">План тренировки<\/string>/);
  assert.match(androidWorkouts, /launchToken[\s\S]*R\.string\.(?:today|activation)_start_plan/);
  assert.match(androidWorkouts, /launchToken[\s\S]*R\.string\.today_edit_plan/);
  assert.match(androidWorkouts, /editLabel = stringResource\(R\.string\.today_edit_plan\)[\s\S]*GroupedSection\([\s\S]*title = editLabel[\s\S]*onOpenPlan\(editToken\)/);
  assert.match(androidWorkouts, /onStartPlan/);
  assert.match(androidWorkouts, /onOpenPlan/);
  assert.match(androidDestinations, /data object AddWorkout[\s\S]*labelRes = R\.string\.title_workout_plan/);
  assert.match(androidNavigation, /startsWith\(AppDestination\.AddWorkout\.route\)[\s\S]*R\.string\.title_workout_plan/);
  assert.doesNotMatch(androidEnglish, /name="action_save_plan"/);
  assert.doesNotMatch(androidEditor, /R\.string\.action_save_plan/);
  for (const [source, expected] of [
    [androidEnglish, ["Smart Coach", "Add exercise", "Build smart workout"]],
    [androidUkrainian, ["Розумний тренер", "Додати вправу", "Створити розумне тренування"]],
    [androidRussian, ["Умный тренер", "Добавить упражнение", "Создать умную тренировку"]]
  ]) {
    for (const copy of expected) {
      assert.ok(source.includes(`>${copy}</string>`), `Missing exact Android plan copy: ${copy}`);
    }
  }

  assertOrdered(androidEditor, [
    "SmartCoachPanel(",
    "itemsIndexed(",
    "onClick = when (primaryAction)",
    "add_workout_choose_training_day"
  ], "Android workout-plan editor");

  for (const operation of [
    "onAddExerciseWithSelection",
    "onRemoveExerciseDraft",
    "onExerciseSelected",
    "onAddSet",
    "onRemoveSet",
    "onSetWeightChanged",
    "onSetRepsChanged",
    "onGenerateSmartWorkout",
    "onCopyWorkoutTemplate"
  ]) {
    assert.match(androidEditor, new RegExp(`\\b${operation}\\b`));
  }
});

test("iOS exposes the same direct Start plan, Edit plan, and editor order", async () => {
  assert.match(
    iosWorkouts,
    /gymText\(\s*"Start",\s*"Почати",\s*"Начать"/s
  );
  assert.match(
    iosWorkouts,
    /gymText\(\s*"Edit plan",\s*"Редагувати план",\s*"Редактировать план"/s
  );
  assertOrdered(iosWorkouts, [
    "_ = onStartPlan(launchSeed)",
    "_ = onAddWorkout(launchSeed)"
  ], "iOS Today recommended actions");
  assert.match(
    iosEditor,
    /navigationTitle\([\s\S]*"Workout plan"[\s\S]*"План тренування"[\s\S]*"План тренировки"/
  );
  assert.doesNotMatch(iosEditor, /"Save plan"/);
  for (const [key, uk, ru] of [
    ["Smart Coach", "Розумний тренер", "Умный тренер"],
    ["Add exercise", "Додати вправу", "Добавить упражнение"],
    ["Build smart workout", "Створити розумне тренування", "Создать умную тренировку"]
  ]) {
    assert.equal(iosTranslation(key, "uk"), uk);
    assert.equal(iosTranslation(key, "ru"), ru);
  }
  const iosEditorStackStart = iosEditor.indexOf("LazyVStack(spacing:");
  const iosEditorStackEnd = iosEditor.indexOf(".padding(.horizontal", iosEditorStackStart);
  const iosEditorStack = iosEditor.slice(iosEditorStackStart, iosEditorStackEnd);
  assert.doesNotMatch(iosEditorStack, /\bhero\b/);
  assert.doesNotMatch(iosEditor, /private var hero: some View/);
  // DESIGN.md "Workout plan editor": the coach-settings summary row now
  // lives inside smartCoachPanel itself (see the coach-settings test above)
  // instead of a separate profilePanel step before it.
  assertOrdered(iosEditorStack, [
    "smartCoachPanel",
    "editorSection",
    "primaryWorkoutAction",
    "secondaryOptions"
  ], "iOS workout-plan editor");

  const iosCoachStart = iosEditor.indexOf("private var smartCoachPanel: some View");
  const iosCoachEnd = iosEditor.indexOf("private var editorSection: some View", iosCoachStart);
  assert.ok(iosCoachStart >= 0 && iosCoachEnd > iosCoachStart);
  const iosCoach = iosEditor.slice(iosCoachStart, iosCoachEnd);
  assert.match(iosCoach, /LazyVGrid\(/);
  assert.match(iosCoach, /GridItem\(\.flexible\(\), spacing: 8\)[\s\S]*GridItem\(\.flexible\(\), spacing: 8\)/);
  assert.doesNotMatch(iosCoach, /ScrollView\(\.horizontal\)/);

  // DESIGN.md Global: "All training-profile settings ... live in one
  // editor: Profile → Training settings; other surfaces show a one-line
  // summary with an 'edit' link." The redesign removed AddWorkoutView's own
  // duplicate Program/Training-days picker (now just the summary row +
  // sheet checked above) — the full picker copy now lives only in the new
  // single editor, ios/GymApp-iOS/GymApp/UI/Components/TrainingSettings.swift.
  assert.doesNotMatch(iosEditor, /"Program"/);
  const iosTrainingSettings = await readFile(
    "ios/GymApp-iOS/GymApp/UI/Components/TrainingSettings.swift",
    "utf8"
  );
  for (const copy of [
    "Goal", "Ціль", "Цель",
    "Split", "Схема тренувань", "Схема тренировок",
    "Workouts per week", "Тренувань на тиждень", "Тренировок в неделю"
  ]) {
    assert.ok(iosTrainingSettings.includes(`"${copy}"`), `Missing exact iOS Training settings copy: ${copy}`);
  }
  for (const copy of [
    "Upper / Lower", "Верх / низ", "Верх/низ",
    "Aesthetic Cut", "Рельєф", "Рельеф"
  ]) {
    assert.ok(iosTrainingGuidance.includes(`"${copy}"`), `Missing exact iOS Coach setting copy: ${copy}`);
  }

  for (const operation of [
    "addExercise",
    "onDeleteExercise",
    "showAlternatives",
    "applySmartCoach",
    "applyPreviousWorkout"
  ]) {
    assert.match(iosEditor, new RegExp(`\\b${operation}\\b`));
  }
  assert.match(iosEditorComponents, /draft\.appendSet\(/);
  assert.match(iosEditorComponents, /draft\.duplicateSet\(id: id\)/);
  assert.match(iosEditorComponents, /draft\.removeSet\(id: id\)/);
  assert.match(iosEditorComponents, /sets\.removeAll/);
  assert.match(iosEditorComponents, /maxSetsPerExercise = 100/);
  assert.match(iosEditorComponents, /maxExercises = 100/);
  assert.match(iosEditorComponents, /draft\.sets\[index\] = value/);
});

test("Edit plan is mutation-free while direct Start plan and editor Start are active-workout transitions", () => {
  assert.match(
    androidWorkouts,
    /editLabel = stringResource\(R\.string\.today_edit_plan\)[\s\S]*GroupedSection\([\s\S]*title = editLabel[\s\S]*onClick = \{ onOpenPlan\(editToken\) \}/
  );
  assert.match(androidNavigation, /onOpenPlan = \{ launchToken[\s\S]*addWorkoutRoute\(launchToken\)/);
  assert.match(androidDestinations, /launchToken\.length in 1\.\.12_000/);
  assert.match(androidDestinations, /Regex\("\^\[A-Za-z0-9_-\]\+\$"\)/);

  const androidDirectNavigationStart = androidNavigation.indexOf(
    "onStartPlan = { launchToken ->"
  );
  const androidDirectNavigationEnd = androidNavigation.indexOf(
    "onOpenPlan = { launchToken ->",
    androidDirectNavigationStart
  );
  assert.ok(
    androidDirectNavigationStart >= 0 && androidDirectNavigationEnd > androidDirectNavigationStart
  );
  const androidDirectNavigation = androidNavigation.slice(
    androidDirectNavigationStart,
    androidDirectNavigationEnd
  );
  assert.match(androidDirectNavigation, /viewModel\.startRecommendedPlan\(launchToken\)/);
  assert.match(androidDirectNavigation, /AppDestination\.ActiveWorkout\.route/);
  assert.match(androidDirectNavigation, /else \{\s*viewModel\.refreshTodayPlan\(\)/);
  assert.doesNotMatch(androidDirectNavigation, /addWorkoutRoute|AddWorkout\.route/);

  const androidDirectStartStart = androidWorkoutListViewModel.indexOf(
    "internal suspend fun startRecommendedPlan(encoded: String): Boolean"
  );
  const androidDirectStartEnd = androidWorkoutListViewModel.indexOf(
    "\n    private fun rejectPendingActivation(",
    androidDirectStartStart
  );
  assert.ok(androidDirectStartStart >= 0 && androidDirectStartEnd > androidDirectStartStart);
  const androidDirectStart = androidWorkoutListViewModel.slice(
    androidDirectStartStart,
    androidDirectStartEnd
  );
  assert.match(androidDirectStart, /recommendedLaunchMutationMutex\.withLock/);
  assert.match(androidDirectStart, /resolveLaunchPlan\(encoded\)/);
  assert.match(androidDirectStart, /SmartWorkoutLaunchOrigin\.Recommended/);
  assert.match(androidDirectStart, /RecommendedWorkoutStartCommitter\.start\(/);
  assert.match(androidDirectStart, /savedStateHandle\[CONSUMED_LAUNCHES_KEY\] = consumed/);
  assert.match(androidDirectStart, /repository\.startActiveWorkout\(/);
  assert.doesNotMatch(
    androidDirectStart,
    /addWorkoutRoute|createWorkout|saveWorkout|syncPlanToWatch|pushWorkoutPlan|Garmin|share/
  );

  const androidCommitterStart = androidTrainingExperience.indexOf(
    "internal object RecommendedWorkoutStartCommitter"
  );
  const androidCommitterEnd = androidTrainingExperience.indexOf(
    "\ninternal data class PendingFirstWorkoutActivation",
    androidCommitterStart
  );
  assert.ok(androidCommitterStart >= 0 && androidCommitterEnd > androidCommitterStart);
  const androidCommitter = androidTrainingExperience.slice(
    androidCommitterStart,
    androidCommitterEnd
  );
  assertOrdered(
    androidCommitter,
    [
      "materializeSmartWorkoutDrafts(plan)",
      "runCatching(claimAndPersist)",
      "startActiveWorkout(drafts)"
    ],
    "Android direct Start one-time claim"
  );
  assert.match(
    androidCommitter,
    /return startActiveWorkout\(drafts\) == StartActiveWorkoutResult\.Started/
  );
  assert.doesNotMatch(androidCommitter, /AlreadyActive|release|rollback/i);

  assert.match(androidEditorViewModel, /fun startWorkout\(\)[\s\S]*repository\.startActiveWorkout\(/);
  const androidLaunchHydrationStart = androidEditorViewModel.indexOf(
    "private fun applyLaunchPlanUnchecked("
  );
  const androidLaunchHydration = androidEditorViewModel.slice(
    androidLaunchHydrationStart,
    androidEditorViewModel.indexOf("\n    fun updateNote", androidLaunchHydrationStart)
  );
  assert.doesNotMatch(androidLaunchHydration, /markDraftDirty\(/);
  const androidSharedHydrationStart = androidEditorViewModel.indexOf(
    "internal suspend fun applySharedWorkoutPlan("
  );
  const androidSharedHydration = androidEditorViewModel.slice(
    androidSharedHydrationStart,
    androidEditorViewModel.indexOf("\n    private fun applyLaunchPlan", androidSharedHydrationStart)
  );
  assert.doesNotMatch(androidSharedHydration, /markDraftDirty\(/);

  assert.match(iosWorkouts, /_ = onAddWorkout\(launchSeed\)/);
  assert.match(iosRoot, /workoutLaunchSeed = launchSeed[\s\S]*showsAddWorkout = true/);
  assert.match(
    iosRoot,
    /onStartPlan: \{ launchSeed in[\s\S]*DirectWorkoutPlanStarter\.start\([\s\S]*showsActiveWorkout = true/
  );
  const iosDirectStart = iosTrainingGuidance.slice(
    iosTrainingGuidance.indexOf("enum DirectWorkoutPlanStarter"),
    iosTrainingGuidance.indexOf("\n}", iosTrainingGuidance.indexOf("enum DirectWorkoutPlanStarter")) + 2
  );
  assert.match(iosDirectStart, /seed\.isValid\(/);
  assert.match(iosDirectStart, /activeWorkoutStore\.draft == nil/);
  assert.match(iosDirectStart, /activeWorkoutStore\.accountStorageKey == workoutStore\.accountStorageKey/);
  assert.match(iosDirectStart, /WorkoutLaunchSeedUseGate\.claim\(/);
  assert.match(iosDirectStart, /activeWorkoutStore\.start\(/);
  assertOrdered(
    iosDirectStart,
    ["WorkoutLaunchSeedUseGate.claim(", "activeWorkoutStore.start("],
    "iOS direct Start one-time claim"
  );
  assert.doesNotMatch(
    iosDirectStart,
    /WorkoutLaunchSeedUseGate\.release\(/,
    "A claimed iOS snapshot must stay consumed after a failed active-workout write"
  );
  assert.doesNotMatch(iosDirectStart, /createWorkout|garminCloud|submit\(|share/);
  const iosFailedClaimRegressionStart = iosCoreParityTests.indexOf(
    "func testDirectSmartPlanStartsExactActiveDraftOnceAndRejectsInvalidState()"
  );
  const iosFailedClaimRegressionEnd = iosCoreParityTests.indexOf(
    "\n    func ",
    iosFailedClaimRegressionStart + 8
  );
  assert.ok(
    iosFailedClaimRegressionStart >= 0 &&
      iosFailedClaimRegressionEnd > iosFailedClaimRegressionStart
  );
  const iosFailedClaimRegression = iosCoreParityTests.slice(
    iosFailedClaimRegressionStart,
    iosFailedClaimRegressionEnd
  );
  assert.match(iosFailedClaimRegression, /let failedSeed = seed\(\)/);
  assert.ok(
    (iosFailedClaimRegression.match(/seed: failedSeed/g) ?? []).length >= 2,
    "iOS must retry the exact failed seed in its one-time-claim regression"
  );
  assert.match(iosFailedClaimRegression, /A claimed exact seed remains consumed/);
  assert.match(iosFailedClaimRegression, /seed: seed\(\)/);
  assert.match(iosFailedClaimRegression, /A fresh seed may retry after the failed exact seed/);
  assert.match(iosFailedClaimRegression, /XCTAssertTrue\(store\.workouts\.isEmpty\)/);
  const iosStart = functionBody(iosEditor, "private func startWorkout()");
  assert.match(iosStart, /activeWorkoutStore\.start\(/);
  assert.doesNotMatch(iosStart, /store\.createWorkout\(|garminCloud\.submit\(/);
});

test("unknown recommended weight becomes explicit zero across every plan boundary", () => {
  assert.match(
    androidEditorViewModel,
    /fun smartWorkoutWeightInput\(weight: Double\?\): String \{[\s\S]*weight \?: 0\.0[\s\S]*WorkoutDataLimits\.isValidWeight\(resolved\)/
  );
  assert.ok(
    (androidEditorViewModel.match(/weight = smartWorkoutWeightInput\(set\.weight\)/g) ?? []).length >= 3,
    "Android must materialize nullable weights for launch, generated, and applied recommendations"
  );
  assert.match(
    androidEditorViewModel,
    /fun parseExerciseInputDrafts\([\s\S]*parseWeightInputOrNull\(set\.weight\)[\s\S]*WorkoutDataLimits\.isValidWeight\(weight\)/
  );
  assert.match(
    androidEditorViewModel,
    /private fun parseDrafts\([^)]*\): List<WorkoutExerciseDraft> =\s*parseExerciseInputDrafts\(drafts\)/
  );
  assert.match(
    androidEditorViewModel,
    /private fun parseNamedDrafts\([\s\S]*parseWeightInputOrNull\(set\.weight\)[\s\S]*WorkoutDataLimits\.isValidWeight\(parsedWeight\)/
  );
  assert.match(
    androidDataLimits,
    /isValidWeight\(weight: Double\)[\s\S]*weight\.isFinite\(\) && weight >= 0\.0 && weight <= MAX_WEIGHT/
  );
  assert.match(androidDataLimits, /isValidReps\(reps: Int\): Boolean = reps in 1\.\.MAX_REPS/);
  assert.match(androidWeightInput, /if \(normalized\.isBlank\(\)\) return null/);
  assert.match(
    androidWeightInput,
    /normalized\.toDoubleOrNull\(\)\?\.takeIf\(WorkoutDataLimits::isValidWeight\)/
  );
  assert.match(
    androidLaunchPlan,
    /fun materializeSmartWorkoutDrafts\([\s\S]*val weight = set\.weight \?: 0\.0[\s\S]*WorkoutDataLimits\.isValidWeight\(weight\)[\s\S]*WorkoutDataLimits\.isValidReps\(set\.reps\)/
  );
  assert.match(
    androidRepository,
    /startActiveWorkout\([\s\S]*requireValidWorkout\([\s\S]*ActiveWorkoutSetEntity\([\s\S]*weight = set\.weight/
  );
  assert.match(
    androidSharedWorkout,
    /set\.weight\.isFinite\(\) && set\.weight in 0\.0\.\.MAX_WEIGHT/
  );
  assert.match(
    androidGarminSyncSecurity,
    /val weight = requiredFiniteDouble\(item, "weight"\)[\s\S]*require\(WorkoutDataLimits\.isValidWeight\(weight\)\)/
  );

  assert.match(iosEditorComponents, /weight = recommendedSet\.weight \?\? 0/);
  assert.doesNotMatch(iosEditorComponents, /requiresWeightSelection/);
  assert.match(
    iosEditorComponents,
    /var isReadyForSave: Bool \{[\s\S]*weight\.isFinite && \(0 \.\.\. 1_000_000\)\.contains\(weight\)/
  );
  assert.match(iosTrainingGuidance, /weight: set\.weight \?\? 0/);
  assert.match(
    iosActiveStore,
    /validate\(weight: Double, reps: Int\)[\s\S]*weight\.isFinite, \(0 \.\.\. maximumWeight\)\.contains\(weight\)[\s\S]*\(1 \.\.\. maximumReps\)\.contains\(reps\)/
  );
  assert.match(
    iosSharedWorkout,
    /set\.weight\.isFinite[\s\S]*\(0 \.\.\. SharedWorkoutLinkEncoder\.maximumWeight\)\.contains\(set\.weight\)/
  );
  assert.match(
    iosGarminCloud,
    /set\.weight\.isFinite[\s\S]*\(0 \.\.\. maximumWeight\)\.contains\(set\.weight\)[\s\S]*\(1 \.\.\. maximumReps\)\.contains\(set\.reps\)/
  );
});

test("ordinary Back preserves the draft while explicit Discard confirms on both native platforms", () => {
  for (const [source, expected] of [
    [androidEnglish, ["Discard plan changes?", "Your edits will be lost.", "Keep editing", "Discard changes"]],
    [androidUkrainian, ["Відкинути зміни плану?", "Зміни буде втрачено.", "Продовжити редагування", "Відкинути зміни"]],
    [androidRussian, ["Отменить изменения плана?", "Изменения будут потеряны.", "Продолжить редактирование", "Отменить изменения"]]
  ]) {
    for (const copy of expected) assert.ok(source.includes(`>${copy}</string>`), `Missing Android copy: ${copy}`);
  }
  assert.match(androidEditor, /workout_plan_discard_title/);
  assert.match(androidEditor, /workout_plan_keep_editing/);
  assert.match(androidEditor, /workout_plan_discard_changes/);
  assert.match(androidEditor, /val requestClose = onNavigateToHistory/);
  assert.match(androidEditor, /BackHandler\(enabled = editorInteractionsLocked\) \{\}/);
  assert.match(
    androidEditor,
    /BackHandler\(enabled = !editorInteractionsLocked, onBack = requestClose\)/
  );
  assert.match(androidEditor, /onDirtyStateChanged\(uiState\.isDirty\)/);
  assert.match(
    androidEditor,
    /onClick = \{ showDiscardConfirmation = true \}[\s\S]*workout_plan_discard_draft/
  );
  assert.match(
    androidEditor,
    /if \(showDiscardConfirmation && !editorInteractionsLocked\) \{[\s\S]*AlertDialog\([\s\S]*onClick = onDiscardPlan/
  );
  assert.match(
    androidNavigation,
    /onNavigateToHistory = \{\s*navController\.navigateUp\(\)\s*\}[\s\S]*onDiscardPlan = \{[\s\S]*viewModel\.discardDraft\(\)[\s\S]*navController\.navigateUp\(\)/
  );

  for (const copy of [
    "Discard plan changes?",
    "Відкинути зміни плану?",
    "Отменить изменения плана?",
    "Your edits will be lost.",
    "Зміни буде втрачено.",
    "Изменения будут потеряны.",
    "Keep editing",
    "Продовжити редагування",
    "Продолжить редактирование",
    "Discard changes",
    "Відкинути зміни",
    "Отменить изменения"
  ]) {
    assert.ok(iosEditor.includes(copy), `Missing iOS copy: ${copy}`);
  }
  assert.match(iosEditor, /\.confirmationDialog\(/);
  assert.match(iosEditor, /interactiveDismissDisabled\(isSaving \|\| hasUnsavedPlanChanges\)/);
  assert.match(iosEditor, /\.allowsHitTesting\(!isSaving\)/);
  assert.match(iosEditor, /action: onClose\s*\)\s*\.disabled\(isSaving\)/);
  assert.match(iosEditor, /let sentDraftState = currentEditorDraftState[\s\S]*guard currentEditorDraftState == sentDraftState else/);
  assert.match(
    iosEditor,
    /ToolbarItem\(placement: \.cancellationAction\)[\s\S]*action: onClose/
  );
  assert.match(
    iosEditor,
    /Button\(role: \.destructive\) \{\s*showingDiscardConfirmation = true/
  );
  assert.match(iosEditor, /role: \.destructive,\s*action: onDiscard/);
});

test("Clear plan is editor-only, confirmed, local, and leaves an actionable empty editor", () => {
  assert.equal(contract.clearPlan.scope, "planEditorOnly");
  assert.equal(contract.clearPlan.visibleWhen, "draftIsNonempty");
  assert.equal(contract.clearPlan.requiresConfirmation, true);
  assert.equal(contract.clearPlan.emptyRepresentation, "zeroExerciseDrafts");
  assert.deepEqual(contract.clearPlan.networkCalls, []);
  assert.equal(contract.clearPlan.historyMutation, "none");
  assert.equal(contract.clearPlan.activeWorkoutMutation, "none");
  assert.equal(contract.clearPlan.accountMutation, "none");
  assert.equal(contract.clearPlan.garminRemoteMutation, "none");
  assert.equal(contract.clearPlan.lateGarminResultMayRestoreClearedState, false);
  assert.equal(contract.clearPlan.resultIsDirty, true);
  assert.deepEqual(contract.clearPlan.emptyStateActionsInOrder, [
    "addExercise"
  ]);
  assert.ok(contract.clearPlan.preserve.includes("trainingProfile"));
  assert.ok(contract.clearPlan.preserve.includes("selectedSmartEffort"));
  assert.ok(contract.clearPlan.clearInOneLocalEditorMutation.includes("garminDraftSubmission"));
  assert.ok(contract.clearPlan.clearInOneLocalEditorMutation.includes("replacementOrAlternativePicker"));

  for (const [source, expected] of [
    [androidEnglish, ["Clear plan", "Clear workout plan?", "All exercises and sets will be removed.", "Keep plan"]],
    [androidUkrainian, ["Очистити план", "Очистити план тренування?", "Усі вправи й підходи буде видалено.", "Залишити план"]],
    [androidRussian, ["Очистить план", "Очистить план тренировки?", "Все упражнения и подходы будут удалены.", "Оставить план"]]
  ]) {
    for (const copy of expected) {
      assert.ok(source.includes(`>${copy}</string>`), `Missing exact Android Clear plan copy: ${copy}`);
    }
  }
  assert.match(
    androidEditor,
    /if \(uiState\.exerciseDrafts\.isNotEmpty\(\)\) \{[\s\S]*showClearConfirmation = true[\s\S]*workout_plan_clear_action/
  );
  assert.match(
    androidEditor,
    /if \(showClearConfirmation && !editorInteractionsLocked\) \{[\s\S]*AlertDialog\([\s\S]*workout_plan_clear_title[\s\S]*workout_plan_clear_message[\s\S]*onClearPlan\(\)/
  );
  const androidClearStart = androidEditorViewModel.indexOf("fun clearWorkoutPlan(): Boolean");
  const androidClearEnd = androidEditorViewModel.indexOf(
    "\n    fun updateExerciseSelection(",
    androidClearStart
  );
  assert.ok(androidClearStart >= 0 && androidClearEnd > androidClearStart);
  const androidClear = androidEditorViewModel.slice(androidClearStart, androidClearEnd);
  for (const mutation of [
    "resetWatchPlanSyncResult()",
    "generatedSmartPlan.value = null",
    "smartAlternativePicker.value = null",
    "exerciseDrafts.value = emptyList()",
    "hasValidationError.value = false",
    "markDraftDirty()"
  ]) {
    assert.ok(androidClear.includes(mutation), `Android Clear plan is missing ${mutation}`);
  }
  assert.doesNotMatch(
    androidClear,
    /trainingProfile|smartWorkoutEffort|workoutDate|note\.value|repository\.|syncClient\.|startActiveWorkout|pushWorkoutPlan/
  );
  assert.match(
    androidEditorViewModel,
    /private fun resetWatchPlanSyncResult\(\) \{\s*watchPlanSyncGeneration \+= 1L[\s\S]*didSyncPlanToWatch\.value = null[\s\S]*watchPlanSyncError\.value = null/
  );
  assert.match(
    androidEditorViewModel,
    /if \(watchPlanSyncResultIsCurrent\(syncGeneration, watchPlanSyncGeneration\)\) \{[\s\S]*didSyncPlanToWatch\.value = true/
  );
  const androidEmptyStart = androidEditor.indexOf("if (uiState.exerciseDrafts.isEmpty()) {");
  const androidEmptyEnd = androidEditor.indexOf("\n        itemsIndexed(", androidEmptyStart);
  assert.ok(androidEmptyStart >= 0 && androidEmptyEnd > androidEmptyStart);
  const androidEmpty = androidEditor.slice(androidEmptyStart, androidEmptyEnd);
  assert.match(androidEmpty, /R\.string\.action_add_exercise/);
  assert.doesNotMatch(androidEmpty, /R\.string\.action_generate_smart_workout/);
  assert.match(
    androidEditor,
    /title = stringResource\(R\.string\.title_exercises\)[\s\S]{0,1500}if \(uiState\.exerciseDrafts\.isNotEmpty\(\)\) \{\s*(?:\/\/[^\n]*\n\s*){0,3}OutlinedIconButton\(\s*onClick = openAddExercisePicker/
  );
  // Add buttons open the exercise picker; a card is appended (and revealed) only once an exercise is chosen.
  assert.match(
    androidEditor,
    /val openAddExercisePicker: \(\) -> Unit = \{ showAddExercisePicker = true \}/
  );
  assert.match(
    androidEditor,
    /revealAppendedDraft = true\s*onAddExerciseWithSelection\(exerciseId\)/
  );
  // DESIGN.md "Workout plan editor": Clear lives in the "⋯" menu after mic and "+".
  assert.match(
    androidEditor,
    /OutlinedIconButton\(\s*onClick = openAddExercisePicker[\s\S]{0,1600}Icons\.Default\.MoreHoriz[\s\S]{0,600}DropdownMenu\([\s\S]{0,1500}showClearConfirmation = true/
  );
  assert.match(
    androidEditor,
    /onClick = when \(primaryAction\) \{[\s\S]*StartSolo -> onStartWorkout[\s\S]*enabled = !primaryActionInProgress &&[\s\S]{0,240}uiState\.exerciseDrafts\.isNotEmpty\(\)/
  );
  assert.match(
    androidEditor,
    /onClick = onSyncPlanToWatch[\s\S]*enabled = selectedExerciseCount > 0/
  );
  assert.match(
    androidEditor,
    /onClick = onShareWorkout[\s\S]*enabled = selectedExerciseCount > 0/
  );

  for (const copy of [
    "Clear plan",
    "Очистити план",
    "Очистить план",
    "Clear workout plan?",
    "Очистити план тренування?",
    "Очистить план тренировки?",
    "All exercises and sets will be removed.",
    "Усі вправи й підходи буде видалено.",
    "Все упражнения и подходы будут удалены.",
    "Keep plan",
    "Залишити план",
    "Оставить план"
  ]) {
    assert.ok(iosEditor.includes(copy), `Missing exact iOS Clear plan copy: ${copy}`);
  }
  assert.match(iosEditor, /if !drafts\.isEmpty \{[\s\S]*showingClearPlanConfirmation = true/);
  assert.match(iosEditor, /\.confirmationDialog\([\s\S]*isPresented: \$showingClearPlanConfirmation/);
  const iosClear = functionBody(iosEditor, "private func clearPlan()");
  for (const mutation of [
    "drafts.removeAll()",
    "latestSmartPlan = nil",
    "smartGeneratedDraftIDs.removeAll()",
    "smartPlanIsStale = false",
    "replacementRequest = nil",
    "garminDraftSubmission = nil"
  ]) {
    assert.ok(iosClear.includes(mutation), `iOS Clear plan is missing ${mutation}`);
  }
  assert.doesNotMatch(
    iosClear,
    /profile\s*=|selectedEffort\s*=|store\.|activeWorkoutStore\.|garminCloud\.|submit\(|onStarted\(|onSaved\(/
  );
  assert.match(iosEditor, /garminDraftSubmission == submission/);
  assert.match(iosEditor, /\.disabled\(isSaving \|\| drafts\.isEmpty \|\| activeWorkoutStore\.draft != nil\)/);
  assert.match(iosEditor, /\.disabled\(isSaving \|\| drafts\.isEmpty\)/);
  assert.match(iosEditor, /drafts\.isEmpty \|\| garminCloud\.isWorking/);
  const iosEmptyStart = iosEditor.indexOf("if drafts.isEmpty {");
  const iosEmptyEnd = iosEditor.indexOf("} else {", iosEmptyStart);
  const iosEmpty = iosEditor.slice(iosEmptyStart, iosEmptyEnd);
  assert.match(iosEmpty, /"Add exercise"/);
  assert.doesNotMatch(iosEmpty, /"Build smart workout"|Button\(action: applySmartCoach\)/);
  assert.doesNotMatch(iosEmpty, /GymContentUnavailableView|"No exercises"|GymPanel/);
  assert.match(iosEmpty, /\.buttonStyle\(GymSecondaryButtonStyle\(\)\)/);
  const iosExerciseHeaderStart = iosEditor.indexOf("private var editorSection: some View");
  const iosExerciseHeaderEnd = iosEditor.indexOf("if drafts.isEmpty {", iosExerciseHeaderStart);
  const iosExerciseHeader = iosEditor.slice(iosExerciseHeaderStart, iosExerciseHeaderEnd);
  assert.match(iosExerciseHeader, /if !drafts\.isEmpty \{[\s\S]*showingExercisePicker = true[\s\S]*Image\(systemName: "plus"\)/);
  assert.doesNotMatch(androidActive, /clear[_A-Za-z]*plan|onClearPlan/i);
  assert.doesNotMatch(iosActive, /clear\s*plan|clearPlan/i);
});

test("Garmin sync submits the edited draft without starting or writing workout history", () => {
  assert.match(androidEnglish, /<string name="action_sync_plan_to_garmin">Sync plan to Garmin<\/string>/);
  assert.match(androidUkrainian, /<string name="action_sync_plan_to_garmin">Синхронізувати план із Garmin<\/string>/);
  assert.match(androidRussian, /<string name="action_sync_plan_to_garmin">Синхронизировать план с Garmin<\/string>/);
  assert.match(androidEditor, /R\.string\.action_sync_plan_to_garmin/);
  const androidSyncStart = androidEditorViewModel.indexOf("fun syncPlanToWatch()");
  const androidSyncEnd = androidEditorViewModel.indexOf("\n    fun openWorkoutTemplatePicker", androidSyncStart);
  assert.ok(androidSyncStart >= 0 && androidSyncEnd > androidSyncStart);
  const androidSync = androidEditorViewModel.slice(androidSyncStart, androidSyncEnd);
  assert.match(androidSync, /parseNamedDrafts\([\s\S]*syncClient\.pushWorkoutPlan\(/);
  assert.doesNotMatch(androidSync, /startActiveWorkout|saveWorkout|createWorkout|addSession/);

  assert.match(
    iosEditor,
    /gymText\(\s*"Sync plan to Garmin",\s*"Синхронізувати план із Garmin",\s*"Синхронизировать план с Garmin"/s
  );
  const iosSync = functionBody(iosEditor, "private func syncPlanToGarmin()");
  const iosSyncKey = functionBody(
    iosEditor,
    "private func currentGarminSyncKey(deviceID: String) throws -> GarminDraftSyncKey"
  );
  assert.match(iosSyncKey, /accountStorageKey: store\.accountStorageKey/);
  assert.match(iosSyncKey, /deviceID: deviceID/);
  assert.match(iosSync, /currentGarminSyncKey\(deviceID: binding\.deviceID\)/);
  assert.match(iosSyncKey, /drafts: drafts/);
  assert.match(iosSync, /garminCloud\.submit\(/);
  assert.match(iosSync, /prepareGarminDraftSubmission\([\s\S]*existing: garminDraftSubmission/);
  assert.match(
    iosEditor,
    /if let existing, existing\.key == key[\s\S]*return existing[\s\S]*clientRequestID: makeRequestID\(\)/
  );
  assert.match(
    iosSync,
    /store\.accountStorageKey == submission\.key\.accountStorageKey[\s\S]*selectedDevice\?\.deviceID == submission\.key\.deviceID[\s\S]*currentGarminSyncKey\(deviceID: binding\.deviceID\) == submission\.key/
  );
  assert.doesNotMatch(iosSync, /store\.createWorkout\(|activeWorkoutStore\.start\(|onSaved\(|onStarted\(/);
});

test("an active workout keeps Continue instead of exposing a second plan editor", () => {
  assert.match(androidWorkouts, /hasActiveWorkout -> \{\s*primaryLabel = stringResource\(R\.string\.action_continue_workout\)/);
  // The destructive action sits in the header "..." menu, never as a full-width red button.
  assert.match(androidWorkouts, /DropdownMenuItem\([\s\S]*R\.string\.active_workout_discard_action[\s\S]*onDiscardWorkout\(\)/);
  assert.doesNotMatch(androidActive, /onAddExerciseDraft|onRemoveExerciseDraft|onGenerateSmartWorkout/);
  assert.match(iosWorkouts, /activeWorkoutDraft != nil[\s\S]*activeFocusLens/);
  assert.match(iosWorkouts, /private var activeFocusLens[\s\S]*"Continue workout"/);
  assert.match(iosRoot, /if activeWorkoutStore\.draft != nil[\s\S]*showsActiveWorkout = true[\s\S]*return false/);
  assert.doesNotMatch(iosActive, /applySmartCoach/);
});

test("browser exposes the same editor contract and validated shared-plan handoff", () => {
  assert.equal(contract.browserException.rootWorkoutEditor, true);
  assert.equal(contract.browserException.sharedWorkoutRoute, "/workout/");
  assert.equal(contract.browserException.browserDraftPersistence, true);
  assert.equal(contract.browserException.continueOnWebsiteAction, true);
  assert.ok(contract.scope.fullEditors.includes("browser"));
  assert.match(rootHtml, /app\.v\d+\.js/);
  assert.match(rootHtml, /shared-workout\.v\d+\.js/);
  assert.match(sharedWorkoutHtml, /shared-workout\.v\d+\.js/);
  assert.match(sharedWorkoutHtml, /landing\.v4\.js/);
  assert.match(sharedWorkoutHtml, /continue-web|Continue on website/);
  assert.doesNotMatch(sharedWorkoutHtml, /<(?:form|input|textarea|select)\b/i);
  assert.match(sharedWorkoutScript, /codec\?\.fromHash|codec\.fromHash/);
  assert.match(sharedWorkoutScript, /ANDROID_SCHEME/);
  assert.match(sharedWorkoutScript, /IOS_SCHEME/);
  assert.match(sharedWorkoutScript, /web: `\$\{CANONICAL_SITE\}#\$\{hash\}`/);
  assert.doesNotMatch(sharedWorkoutScript, /localStorage|indexedDB|createWorkout|startWorkout/);
});

test("Android exercise card matches the iOS compact set rows and single actions menu", async () => {
  const card = androidEditor.slice(
    androidEditor.indexOf("private fun ExerciseDraftCard("),
    androidEditor.indexOf("private fun SmartRecommendationPanel(")
  );
  const shared = await readFile("app/src/main/java/com/example/gymapp/ui/screens/WorkoutExerciseCardComponents.kt", "utf8");
  // The card is built from the same pieces as the active and saved workout cards, highlighted and never collapsible.
  assert.match(card, /WorkoutExerciseCardShell\((?:modifier = modifier, )?highlighted = true\)[\s\S]{0,200}WorkoutExerciseCardHeader\([\s\S]{0,200}onToggleExpanded = null/);
  assert.match(card, /WorkoutExerciseMedia\(/);
  // One "⋯" menu (shared overflow): Replace with similar (only with an exercise) + destructive Delete.
  assert.match(card, /WorkoutExerciseMenu\([\s\S]{0,900}removeLabel = stringResource\(R\.string\.action_delete\)[\s\S]{0,600}if \(selectedExercise != null\)[\s\S]{0,300}R\.string\.editor_replace_with_similar/);
  assert.match(shared, /Icons\.Default\.MoreVert[\s\S]{0,1800}extraItems \{ expanded = false \}[\s\S]{0,300}text = removeLabel/);
  assert.match(card, /R\.string\.editor_last_logged/);
  assert.doesNotMatch(card, /isExpanded|ExpandLess|ExpandMore|ExerciseMuscleBreakdownCard|OutlinedButton|TintedButton|OutlinedTextField|MoreHoriz/);
  assert.doesNotMatch(card, /action_copy_last|action_apply_last_weight|R\.string\.cd_remove_exercise/);
  // Set row: shared number badge + shared weight/reps capsules + named trash (the stepper keeps reps at 1 or more).
  assert.match(card, /SetNumberBadge\(number\)[\s\S]{0,200}SetEditorCapsules\([\s\S]{0,700}allowedWeights = allowedWeights[\s\S]{0,500}R\.string\.cd_delete_set_named/);
  assert.match(shared, /canStepReps\(reps, -1\)[\s\S]{0,200}steppedReps\(reps, -1\)/);
  assert.match(androidEditor, /uiState\.exerciseLoadProfiles\[it\]\?\.allowedWeightsKg/);
  // Compact tonal pills under the capsules: Last, Prev., Copy; the redundant "+2.5" chip is gone.
  assert.match(card, /editor_chip_last_weight[\s\S]{0,400}enabled = lastWeight != null[\s\S]{0,400}editor_chip_previous[\s\S]{0,300}enabled = position > 0[\s\S]{0,400}editor_chip_copy/);
  assert.doesNotMatch(card, /editor_chip_plus_step|StepCapsule\(/);
  // "+ Set" is a tinted capsule footer button (accent 15% fill, no border, no dashes) that keeps the "Add planned set" accessibility label.
  assert.match(card, /R\.string\.action_add_planned_set[\s\S]*WorkoutFooterButton\([\s\S]{0,200}R\.string\.editor_add_set_short[\s\S]{0,200}accessibilityLabel = addSetDescription[\s\S]{0,100}tinted = true/);
  assert.doesNotMatch(card, /dashed = |dashPathEffect/);
  const footerButton = shared.slice(shared.indexOf("internal fun WorkoutFooterButton("));
  assert.match(footerButton, /GymCapsuleShape[\s\S]{0,1400}if \(tinted\) \{\s*Modifier\.background\(primary\.copy\(alpha = if \(enabled\) 0\.15f else 0\.07f\)\)/);
  assert.doesNotMatch(footerButton.slice(0, footerButton.indexOf("\n}\n")), /dashPathEffect|dashed/);
  // iOS: the same capsule, accent 15% fill, no dashed outline (the type keeps its historical name).
  const iosCards = await readFile("ios/GymApp-iOS/GymApp/UI/Components/WorkoutExerciseCardComponents.swift", "utf8");
  const iosAddButton = iosCards.slice(iosCards.indexOf("struct GymDashedAddButton"));
  assert.match(iosAddButton, /\.background\(GymTheme\.primary\.opacity\(0\.15\), in: Capsule\(\)\)/);
  assert.doesNotMatch(iosAddButton.slice(0, iosAddButton.indexOf("\n}\n")), /dash:|strokeBorder/);
  // Compact header (active workout, both platforms): no collapse chevron, a title of up to two lines,
  // and the 48dp / 48pt preview; the plan editor keeps its full-size header.
  assert.match(shared, /compact: Boolean = false,[\s\S]{0,3000}if \(onToggleExpanded != null && !compact\) \{\s*Icon\(\s*imageVector = if \(expanded\) Icons\.Default\.ExpandLess/);
  assert.match(shared, /maxLines = if \(onToggleExpanded == null \|\| compact\) 2 else Int\.MAX_VALUE/);
  assert.match(shared, /width = if \(compact\) 48\.dp else 76\.dp,\s*height = if \(compact\) 48\.dp else 64\.dp/);
  assert.match(iosCards, /var compact = false[\s\S]{0,4000}if !compact \{\s*Image\(systemName: isCollapsed \? "chevron\.down" : "chevron\.up"\)/);
  assert.match(iosCards, /\.lineLimit\(compact \? 2 : nil\)/);
  assert.match(await readFile("app/src/main/java/com/example/gymapp/ui/screens/ActiveWorkoutScreen.kt", "utf8"), /compact = true,/);
  assert.match(await readFile("ios/GymApp-iOS/GymApp/UI/Screens/ActiveWorkoutView.swift", "utf8"), /compact: true,/);
  // "+ Add exercise" is a tinted footer after the exercise list and reuses the existing add flow.
  assert.match(androidEditor, /itemsIndexed\([\s\S]*if \(uiState\.exerciseDrafts\.isNotEmpty\(\)\) \{\s*item\(key = "workout_plan_add_exercise_footer"\)[\s\S]{0,700}WorkoutFooterButton\([\s\S]{0,500}onClick = openAddExercisePicker[\s\S]*if \(uiState\.hasValidationError\)/);
  for (const [key, en, uk, ru] of [
    ["editor_chip_last_weight", "Last", "Ост. вага", "Посл. вес"],
    ["editor_chip_previous", "Prev.", "Попер.", "Пред."],
    ["editor_chip_copy", "Copy", "Копія", "Копия"],
    ["editor_add_set_short", "+ Set", "+ Підхід", "+ Подход"],
    ["editor_replace_with_similar", "Replace with similar", "Замінити схожою", "Заменить похожим"]
  ]) {
    assert.match(androidEnglish, new RegExp(`name="${key}">${en.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}<`));
    assert.match(androidUkrainian, new RegExp(`name="${key}">${uk.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}<`));
    assert.match(androidRussian, new RegExp(`name="${key}">${ru.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}<`));
  }
  assert.match(androidEditorViewModel, /fun copyPreviousSet\([\s\S]*fun duplicateSet\(/);
});

test("Move up and Move down reorder exercises on every client: plan editor and running workout", async () => {
  // Same two labels everywhere.
  for (const [key, en, uk, ru] of [
    ["workout_exercise_move_up", "Move up", "Перемістити вище", "Переместить выше"],
    ["workout_exercise_move_down", "Move down", "Перемістити нижче", "Переместить ниже"]
  ]) {
    assert.match(androidEnglish, new RegExp(`name="${key}">${en}<`));
    assert.match(androidUkrainian, new RegExp(`name="${key}">${uk}<`));
    assert.match(androidRussian, new RegExp(`name="${key}">${ru}<`));
  }
  const iosCards = await readFile("ios/GymApp-iOS/GymApp/UI/Components/WorkoutExerciseCardComponents.swift", "utf8");
  assert.match(iosCards, /gymText\("Move up", "Перемістити вище", "Переместить выше"/);
  assert.match(iosCards, /gymText\("Move down", "Перемістити нижче", "Переместить ниже"/);
  assert.match(pwaSource, /tx3\("Move up", "Перемістити вище", "Переместить выше"\)/);
  assert.match(pwaSource, /tx3\("Move down", "Перемістити нижче", "Переместить ниже"\)/);

  // Plan editor: move by one, clamped at the ends, a no-op at an edge; the matching menu item is disabled there.
  assert.match(androidEditorViewModel, /fun movedExerciseDraft\([\s\S]{0,500}coerceIn\(0, drafts\.lastIndex\)[\s\S]{0,600}fun movedExerciseDraftTo\([\s\S]{0,300}toIndex == from\) return null/);
  assert.match(androidEditorViewModel, /fun moveExerciseDraft\(draftId: Long, offset: Int\): Boolean/);
  assert.match(androidEditor, /canMoveUp = index > 0,\s*canMoveDown = index < uiState\.exerciseDrafts\.lastIndex/);
  assert.match(iosEditor, /onMoveUp: visibleIndex > 0/);
  assert.match(iosEditor, /onMoveDown: visibleIndex < visibleDraftIDs\.count - 1/);
  assert.match(iosCards, /\.disabled\(onMoveUp == nil\)[\s\S]{0,300}\.disabled\(onMoveDown == nil\)/);
  assert.match(pwaSource, /disabled: blockIndex <= 0[\s\S]{0,400}disabled: blockIndex >= draftBlockCount - 1/);
  assert.match(pwaSource, /function moveDraftBlockTo\(from, to, \{ restoreFocus = false, silent = false \} = \{\}\)[\s\S]{0,700}persistWorkoutDraft\(\);\s*render\(\);/);
  assert.match(pwaSource, /function moveDraftBlock\(index, offset\)[\s\S]{0,300}moveDraftBlockTo\(index, index \+ offset, \{ restoreFocus: true \}\)/);

  // A lone exercise offers no move items on any client.
  assert.match(iosCards, /if onMoveUp != nil \|\| onMoveDown != nil/);
  assert.match(pwaSource, /draftBlockCount > 1/);

  // Running workout: refused in a live room, revision/raw checked, nothing written at an edge, undo untouched.
  assert.match(androidRepository, /suspend fun moveActiveWorkoutExercise(?:Resolving)?\([\s\S]{0,2600}LivePlanFrozen[\s\S]{0,900}NoChange[\s\S]{0,900}advanceRevisionKeepingUndoable/);
  assert.match(iosActiveStore, /func moveExercise\([\s\S]{0,400}assertStructuralChangeAllowed[\s\S]{0,900}guard current\.exercises\.indices\.contains\(targetIndex\), targetIndex != index else \{\s*return current\s*\}/);
  assert.match(iosActive, /private func moveExercise\([\s\S]{0,300}planIsFrozenForCurrentDraft/);
  const pwaMove = pwaSource.slice(pwaSource.indexOf("async function moveActiveWorkoutExerciseTo("));
  assert.match(pwaMove, /^async function moveActiveWorkoutExerciseTo\([^)]*\) \{\s*if \(!activeWorkout \|\| liveWorkoutBinding\?\.localWorkoutId === activeWorkout\.id\) return false;/);
  assert.match(pwaMove, /loaded\.raw !== expectedRaw[\s\S]{0,500}activeExerciseMoveToIndex\(loaded\.workout, blockId, toIndex\)[\s\S]{0,1200}carryActiveWorkoutUndoMarker\(/);
  // The +/-1 entry point and the drag drop share that one writer.
  assert.match(pwaSource, /async function moveActiveWorkoutExercise\(blockId, offset[^)]*\) \{[\s\S]{0,400}moveActiveWorkoutExerciseTo\(blockId, target\.to, expectedRaw\)/);
  assert.match(pwaSource, /async function requestMoveActiveExerciseTo\(blockId, toIndex\)/);
  // The running-workout items sit with the other exercise actions and are disabled at an edge.
  assert.match(pwaSource, /activeExerciseMoveTarget\(activeWorkout, blockId, offset\) \? "" : ` disabled aria-disabled="true"`/);
});
