import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const ios = "ios/GymApp-iOS";
const languages = ["en", "uk", "ru"];

test("iPhone app declares the HealthKit entitlement and read usage strings in EN/UK/RU", async () => {
  const entitlements = await readFile(`${ios}/GymApp/GymApp.entitlements`, "utf8");
  assert.match(entitlements, /<key>com\.apple\.developer\.healthkit<\/key>\s*<true\/>/);
  assert.match(entitlements, /<key>com\.apple\.developer\.healthkit\.access<\/key>\s*<array\/>/);

  const infoPlist = await readFile(`${ios}/GymApp/Resources/Info.plist`, "utf8");
  assert.match(infoPlist, /<key>NSHealthShareUsageDescription<\/key>/);
  // App Store Connect rejects the upload (90683) without this key, although the iPhone app
  // never asks for write access; the read-only test below guards that.
  assert.match(infoPlist, /<key>NSHealthUpdateUsageDescription<\/key>/);

  for (const language of languages) {
    const strings = await readFile(
      `${ios}/GymApp/Resources/${language}.lproj/InfoPlist.strings`,
      "utf8"
    );
    for (const key of ["NSHealthShareUsageDescription", "NSHealthUpdateUsageDescription"]) {
      const match = strings.match(new RegExp(`"${key}"\\s*=\\s*"([^"]+)";`));
      assert.ok(match, `${language} ${key}`);
      assert.ok(match[1].length > 40, `${language} ${key} is a real sentence`);
    }
  }
});

test("the import is read-only: no HealthKit write types or share requests", async () => {
  const service = await readFile(`${ios}/GymApp/Services/HealthKitImportService.swift`, "utf8");
  assert.match(service, /requestAuthorization\(toShare: \[\], read:/);
  assert.doesNotMatch(service, /HKWorkoutBuilder|HKQuantitySample\(|HKHealthStore\(\)\.save|store\.save\(\[/);
  assert.match(service, /completeFileProtectionUntilFirstUserAuthentication/);
  assert.match(service, /isExcludedFromBackupKey/);
});

test("the contract's Apple Health constants are mirrored in the rules", async () => {
  const contract = JSON.parse(await readFile("shared/health-import-v1.json", "utf8"));
  const rules = await readFile(`${ios}/GymApp/Services/HealthImportRules.swift`, "utf8");
  const kit = contract.stores.healthKit;
  assert.ok(rules.includes(`"${kit.receiptKeyPrefix}"`));
  assert.ok(rules.includes(`"${kit.notePrefix}"`));
  for (const id of kit.ownSourceIds) assert.ok(rules.includes(`"${id}"`), id);
  for (const type of kit.gymExerciseTypes) assert.ok(rules.includes(`"${type}"`), type);
});

test("privacy documents describe the opt-in read-only Apple Health import", async () => {
  const policy = await readFile(`${ios}/AppStore/privacy-policy.html`, "utf8");
  for (const phrase of ["Apple Health (HealthKit)", "Apple Health (HealthKit) лише", "Apple Health (HealthKit) только"]) {
    assert.ok(policy.includes(phrase), phrase);
  }
  assert.doesNotMatch(policy, /Motion &amp; Fitness, or HealthKit/);
  assert.doesNotMatch(policy, /Motion &amp; Fitness або HealthKit/);
  assert.doesNotMatch(policy, /«Движению и фитнесу» или HealthKit/);

  for (const file of ["APP_PRIVACY.md", "REVIEW_NOTES.md"]) {
    const text = await readFile(`${ios}/AppStore/${file}`, "utf8");
    assert.match(text, /read-only/i, file);
    assert.match(text, /Apple Health/, file);
    assert.doesNotMatch(text, /or HealthKit access\./, file);
    assert.doesNotMatch(text, /microphone, HealthKit, Motion/, file);
  }
});

test("privacy documents say the Apple Watch app saves its workouts to Apple Health", async () => {
  const policy = await readFile(`${ios}/AppStore/privacy-policy.html`, "utf8");
  for (const phrase of [
    "saves the workout to Apple Health",
    "зберігає тренування в Apple Health",
    "сохраняет тренировку в Apple Health",
    "never writes to Health Connect",
  ]) {
    assert.ok(policy.includes(phrase), phrase);
  }
  // The blanket claims were true only before the watch app existed.
  assert.doesNotMatch(policy, /it only reads, never writes to Apple Health/);
  assert.doesNotMatch(policy, /він лише читає, ніколи не записує/);
  assert.doesNotMatch(policy, /оно только читает, никогда не записывает/);

  for (const file of ["APP_PRIVACY.md", "REVIEW_NOTES.md"]) {
    const text = await readFile(`${ios}/AppStore/${file}`, "utf8");
    assert.match(text, /com\.setforge\.gymapp\.ios\.watchkitapp/, file);
    assert.match(text, /saves the workout to Apple Health/, file);
    assert.doesNotMatch(text, /the app never writes to Health\)/, file);
    assert.doesNotMatch(text, /\. It never writes to Apple Health/, file);
    assert.doesNotMatch(text, /are never written back/, file);
  }
  const notes = await readFile(`${ios}/AppStore/REVIEW_NOTES.md`, "utf8");
  assert.match(notes, /NSHealthShareUsageDescription/);
  assert.match(notes, /NSHealthUpdateUsageDescription/);

  const play = await readFile("app/PLAY_DATA_SAFETY.md", "utf8");
  for (const phrase of [
    "android.permission.health.READ_EXERCISE",
    "android.permission.health.READ_TOTAL_CALORIES_BURNED",
    "Health Connect permissions declaration",
    "Wearable Data Layer",
  ]) {
    assert.ok(play.includes(phrase), phrase);
  }
});

test("the Apple Watch start screen says workouts are saved to Apple Health", async () => {
  const start = await readFile(`${ios}/GymAppWatch/Views/StartView.swift`, "utf8");
  assert.match(start, /Text\(model\.text\(\.savesToHealth\)\)/);
  const text = await readFile(`${ios}/GymAppWatchShared/WatchText.swift`, "utf8");
  assert.match(
    text,
    /\.savesToHealth: \("Workouts are saved to Apple Health", "Тренування зберігаються в Apple Health", "Тренировки сохраняются в Apple Health"\)/
  );
});
