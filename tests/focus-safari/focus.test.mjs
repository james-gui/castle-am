import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import vm from "node:vm";

const read = file => readFileSync(new URL("../../ios/Focus/Safari/" + file, import.meta.url), "utf8");
const manifest = JSON.parse(read("manifest.json"));
const hosts = ["news.ycombinator.com", "instagram.com", "www.instagram.com", "www.youtube.com",
  "m.youtube.com", "www.tiktok.com", "www.reddit.com"];
const valid = { active: true, resume: false, url: "castlefocus://watch?ticket=AA583034-DAA6-4304-831F-EAE1705DBD3F" };
const inactive = { active: false };
const clone = value => JSON.parse(JSON.stringify(value));

function worker(result = valid, lastError) {
  let receive;
  const calls = [];
  const runtime = {
    id: "castle", getManifest: () => manifest, lastError,
    onMessage: { addListener: fn => { receive = fn; } },
    sendNativeMessage(_id, data, reply) { calls.push(clone(data)); reply(result); }
  };
  vm.runInNewContext(read("background.js"), { browser: { runtime }, URL });
  function check(host = hosts[0], sender = {}, message = {}) {
    let reply;
    const source = { id: runtime.id, frameId: 0, url: "https://" + host + "/private?id=1", ...sender };
    receive({ kind: "check", host, ...message }, source, value => { reply = clone(value); });
    return reply;
  }
  return { calls, check };
}

test("only the seven approved HTTPS origins and the native messaging permission", () => {
  assert.deepEqual(manifest.permissions, ["nativeMessaging"]);
  assert.deepEqual(manifest.content_scripts, [{
    matches: hosts.map(host => "https://" + host + "/*"),
    js: ["gate.js"], all_frames: false, run_at: "document_start"
  }]);
  for (const key of ["externally_connectable", "host_permissions", "optional_permissions", "optional_host_permissions"])
    assert.equal(manifest[key], undefined);
});

test("only a host and kind cross into native code, even when a URL contains private data", () => {
  const { calls, check } = worker({ ...valid, extra: "private" });
  for (const host of hosts) assert.deepEqual(check(host, {}, { extra: "private" }), valid);
  assert.deepEqual(calls, hosts.map(host => ({ kind: "check", host })));
});

test("untrusted senders, embedded pages, origin mismatches and invalid messages never reach native code", () => {
  const { calls, check } = worker();
  const host = hosts[0];
  for (const sender of [{ frameId: 2 }, { frameId: undefined }, { id: "other" },
    { url: "https://www.youtube.com" }, { url: "http://" + host }, { url: "https://" + host + ":8000" },
    { origin: "null" }, { url: "blob:https://" + host + "/id" }, { url: "bad" }]) {
    assert.deepEqual(check(host, sender), inactive);
  }
  for (const value of ["www.instagram.com.invalid", "youtube.com", "sub." + host, "www.reddit.com."])
    assert.deepEqual(check(value), inactive);
  assert.deepEqual(check(host, {}, { kind: "open" }), inactive);
  assert.deepEqual(check(host, {}, { host: [host] }), inactive);
  assert.equal(calls.length, 0);
});

test("only a validated watch link can be shown, and errors fail open", () => {
  for (const url of ["https://example.com", "javascript:void(0)", valid.url + "&extra=1",
    valid.url + "#", valid.url + "\n", valid.url.slice(0, -1), valid.url.replace("watch?", "watch/?")])
    assert.deepEqual(worker({ ...valid, url }).check(), inactive);
  for (const response of [null, inactive, { ...valid, resume: 1 }, { ...valid, active: "true" }])
    assert.deepEqual(worker(response).check(), inactive);
  assert.deepEqual(worker(valid, { message: "disabled" }).check(), inactive);
  const resumed = { ...valid, resume: true };
  assert.deepEqual(worker(resumed).check(), resumed);
});
