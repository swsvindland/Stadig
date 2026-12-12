import { test } from "node:test";
import assert from "node:assert/strict";
import * as site from "../src/content/site.ts";

test("Stadig Premium's page says what it is and what it adds", () => {
  const { premium } = site;
  assert.equal(premium.name, "Stadig Premium");
  assert.equal(premium.oneLiner, "Stadig on iPhone, Android and the web, with an account.");
  assert.deepEqual(premium.platforms, ["iPhone", "Android", "Web"]);
  assert.deepEqual(premium.adds.items.map((f) => f.title), [
    "Your history, on a server", "A photo or a sentence, on any phone", "A live food database", "AI meal prep", "Programs you write",
  ]);
  assert.equal(premium.trial.value, "21");
});

test("a Premium store link, once set, is the store's own id-only address", () => {
  for (const g of site.premium.get) {
    if (g.url === null) continue;
    assert.match(g.url, g.store === "App Store"
      ? /^https:\/\/apps\.apple\.com\/app\/id\d+$/
      : /^https:\/\/play\.google\.com\/store\/apps\/details\?id=dev\.svindland\.fitness$/);
  }
});

test("Premium's prices, once given, are decimal strings with a currency code", () => {
  for (const o of site.premium.offers ?? []) {
    assert.ok(o.name);
    assert.match(o.price, /^\d+(\.\d{2})?$/);
    assert.match(o.priceCurrency, /^[A-Z]{3}$/);
  }
});

test("the nav reaches Premium", () => {
  assert.deepEqual(site.nav.find((n) => n.href === "/premium"), { href: "/premium", label: "Premium" });
});
