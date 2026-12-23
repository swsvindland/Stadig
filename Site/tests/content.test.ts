import { test } from "node:test";
import assert from "node:assert/strict";
import * as site from "../src/content/site.ts";
import { linkParts } from "../src/lib/links.ts";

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

const promise = /\bfree\b(?![- ]weight)|no account|nothing to sign up|no analytics|third-party|no tiers|nothing to unlock|no ads|offline|open source/i;
const namesBoth = (s: string) => s.includes("Stadig Lift") && s.includes("Stadig Macro");
const familyLines = () => [
  site.brand.description, site.brand.lede, site.brand.free, site.brand.price, site.llmsSummary,
  site.homeFree.aside, site.homeFree.title, site.homeFree.lede,
  ...site.different.map((d) => `${d.title} ${d.body}`),
  ...site.principles.map((p) => `${p.title} ${p.body}`),
  ...site.faq.map((f) => `${f.q} ${f.a}`),
  site.pageCopy.faq.description, site.pageCopy.privacy.description,
  site.pageCopy.principles.description, site.pageCopy.principles.lede, site.pageCopy.principles.checked,
];

test("every family-level free-app promise names Stadig Lift and Stadig Macro", () => {
  for (const line of familyLines()) if (promise.test(line)) assert.ok(namesBoth(line), line);
});

test("the Free section names the app it's about", () => {
  for (const name of ["Stadig Lift", "Stadig Macro", "Stadig Lift and Stadig Macro"]) {
    for (const line of [site.freeSection.label(name), site.freeSection.note(name), site.freeSection.data(name)]) assert.ok(line.includes(name), line);
  }
});

test("the Free section's label agrees in number", () => {
  assert.equal(site.freeSection.label("Stadig Lift"), "What Stadig Lift costs: nothing");
  assert.equal(site.freeSection.label("Stadig Lift and Stadig Macro"), "What Stadig Lift and Stadig Macro cost: nothing");
});

test("the FAQ says what each app costs and which are open source", () => {
  const answer = (q: string) => site.faq.find((f) => f.q === q)!.a;
  for (const name of ["Stadig Lift", "Stadig Macro", "Stadig Premium"]) assert.ok(answer("What does it cost?").includes(name), name);
  assert.match(answer("What does it cost?"), /21 days/);
  assert.match(answer("Is it open source?"), /Stadig Premium is closed source\./);
});

test("linkParts lifts [text](href) out of plain text", () => {
  assert.deepEqual(linkParts("See [the policy](/premium/privacy)."), [{ text: "See " }, { text: "the policy", href: "/premium/privacy" }, { text: "." }]);
  assert.deepEqual(linkParts("[a](/a)[b](https://b.example)"), [{ text: "a", href: "/a" }, { text: "b", href: "https://b.example" }]);
  assert.deepEqual(linkParts("No links here"), [{ text: "No links here" }]);
});

test("Stadig Premium shares the first three principles and trades the other four", () => {
  const titles = (s: "shares" | "trades") => site.principles.filter((p) => p.premium === s).map((p) => p.title);
  assert.deepEqual(titles("shares"), ["Prescribe, don't describe", "Real-world tests, not time in the app", "No XP and no streaks"]);
  assert.deepEqual(titles("trades"), ["Offline first", "Private by construction", "Free, all of it", "No third-party code"]);
});

test("the home page's Premium section says which apps are open source", () => {
  assert.match(site.homePremium.body, /Stadig Lift and Stadig Macro are free and open source/);
  assert.match(site.homePremium.body, /closed source/);
});

test("the llms summary says what's free, what's paid and what's open source", () => {
  for (const s of ["Stadig Lift", "Stadig Macro", "Stadig Premium", "closed source", "shares the first three"]) assert.ok(site.llmsSummary.includes(s), s);
});

const legal = () => [site.premiumPrivacy, site.premiumTerms, site.premiumDelete];
const bodies = () => legal().flatMap((p) => [p.lede, ...p.sections.flatMap((s) => s.items.map((i) => i.body))]);

test("Premium's privacy page says what each service receives, and how to delete it all", () => {
  const terms = site.premiumPrivacy.sections.flatMap((s) => s.items.map((i) => i.term));
  for (const name of ["Clerk", "RevenueCat", "PostHog", "Expo", "OpenRouter", "Laravel Cloud", "Neon", "Cloudflare R2", "Resend", "A food database provider"]) {
    assert.ok(terms.includes(name), name);
  }
  assert.match(JSON.stringify(site.premiumPrivacy), /Settings, then Delete account/);
  assert.match(JSON.stringify(site.premiumPrivacy), /\(\/premium\/delete-account\)/);
});

// Google Play checks this page: it has to name the app and developer as the store does, and work without the app.
test("the account deletion page says how, what goes, what stays, and that a subscription needs cancelling", () => {
  const t = JSON.stringify(site.premiumDelete);
  for (const part of ["Stadig Premium", "OmegaFyt", "Svindland Software LLC", "Delete account", "progress photo", "up to 30 days", "PostHog", "RevenueCat", "doesn't cancel"]) {
    assert.ok(t.includes(part), part);
  }
  assert.ok(site.premiumLinks.some((l) => l.href === "/premium/delete-account"));
});

test("the deletion form goes to Premium's server, and the page promises only what that does", () => {
  const { request } = site.premiumDelete;
  assert.match(request.action, /^https:\/\/[^/]+\/api\/AccountDeletion$/);
  assert.match(request.note, /24 hours/);
  // Nobody does this by hand any more, and no record is left for someone to ask about.
  const t = JSON.stringify([site.premiumDelete, site.premiumPrivacy]);
  for (const old of ["within 30 days of you asking", "private tracker", "aren't deleted with it", "leaves them"]) assert.ok(!t.includes(old), old);
});

test("the terms say how the subscription renews and how to cancel it", () => {
  const t = JSON.stringify(site.premiumTerms);
  for (const clause of ["renews automatically", "at least 24 hours before", "within 24 hours before", "doesn't cancel it", "21-day trial"]) assert.ok(t.includes(clause), clause);
});

// A path on this site, or https. Not "//host" or "/\host", which browsers read as another host.
const safeHref = /^(\/(?![\/\\])|https:\/\/)/;

test("links in the legal and principles text go to this site or to https", () => {
  for (const text of [...bodies(), site.principlesPremium, site.pageCopy.support.security]) {
    for (const part of linkParts(text)) if (part.href) assert.match(part.href, safeHref, part.href);
  }
  for (const href of ["//evil.example", "/\\evil.example", "javascript:alert(1)", "premium/privacy", "http://example.com"]) {
    assert.doesNotMatch(href, safeHref, href);
  }
});

test("the Premium legal pages carry no unanswered owner question", () => {
  for (const page of legal()) assert.doesNotMatch(JSON.stringify(page), /\[\[owner/);
});
