import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { check } from "./checker.ts";
import { LOCK_SCREEN_FOCUS } from "./types.ts";

const load = (path: string) => JSON.parse(readFileSync(new URL(path, import.meta.url), "utf8"));
const weather = load("./examples/weather.json");

test("Lock Screen focus is additive and does not add a Home Screen size", () => {
  const schema = load("./schema.json");
  assert.deepEqual(schema.$defs.lockScreenFocus.enum, LOCK_SCREEN_FOCUS);
  assert.deepEqual(Object.keys(schema.properties.lockScreen.properties), ["rectangular", "circular"]);
  assert.equal(schema.properties.lockScreen.additionalProperties, false);
  assert.equal(schema.properties.lockScreen.minProperties, 1);
  assert.equal(check(weather).ok, true);
  for (const focus of LOCK_SCREEN_FOCUS) {
    for (const family of ["rectangular", "circular"]) {
      const result = check({ ...weather, lockScreen: { [family]: focus } });
      assert.deepEqual(result.errors, []);
    }
  }
  assert.ok(check({ ...weather, lockScreen: { rectangular: "temperatureAndIcon", circular: "value" } }).ok);
});

test("reject malformed or unsupported accessories, including an accessory in layouts", () => {
  for (const lockScreen of [null, [], {}, "temperature", { inline: "value" },
    { circular: null }, { rectangular: "full" }, { circular: { type: "text" } }]) {
    const result = check({ ...weather, lockScreen });
    assert.ok(result.errors.some(({ path }) => path.startsWith("lockScreen")), JSON.stringify(lockScreen));
  }
  assert.equal(check({ ...weather, layouts: { circular: weather.layouts.small } }).ok, false);
});
