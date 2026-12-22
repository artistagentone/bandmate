// Builds the gate and bridge with a throwaway key and drives them over HTTP.
import assert from "node:assert/strict";
import { execFileSync, spawn } from "node:child_process";
import { generateKeyPairSync, sign } from "node:crypto";
import { mkdtempSync, rmSync } from "node:fs";
import http from "node:http";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";

const pair = () => generateKeyPairSync("ec", { namedCurve: "P-384" });
const ours = pair();
const jwk = ours.publicKey.export({ format: "jwk" });
const base = {
  v: 1, typ: "entitlement", kid: "test", alg: "ES384", iss: "https://accounts.artistagent.one",
  aud: "agent-one-desktop", capabilities: ["bandmate.studio"],
  issuedAt: new Date().toISOString(), graceUntil: new Date(Date.now() + 3.6e6).toISOString(),
};
const pass = (claims = {}, key = ours.privateKey) => {
  const part = Buffer.from(JSON.stringify({ ...base, ...claims })).toString("base64url");
  return `a1ent1.${part}.${sign("sha384", Buffer.from(part), { key, dsaEncoding: "ieee-p1363" }).toString("base64url")}`;
};
const call = (method, path, body, headers = {}) => new Promise((resolve, reject) => {
  const request = http.request({ host: "127.0.0.1", port: 18977, method, path,
    headers: { ...(body ? { "content-type": "application/json" } : {}), ...headers } }, (response) => {
    let text = "";
    response.on("data", (chunk) => (text += chunk));
    response.on("end", () => resolve([response.statusCode, JSON.parse(text)]));
  });
  request.on("error", reject);
  request.end(body ? JSON.stringify(body) : undefined);
});

test("bandmate plays only for a paid Agent One account", async () => {
  const dir = mkdtempSync(join(tmpdir(), "bandmate-test-"));
  const binary = join(dir, "bandmate-harness");
  execFileSync("clang++", ["-fobjc-arc", "-std=c++17", "-DAGENT_ONE_KID=\"test\"", `-DAGENT_ONE_KEY_X="${jwk.x}"`,
    `-DAGENT_ONE_KEY_Y="${jwk.y}"`, "src/AgentOneGate.mm", "src/AgentOneBridge.mm", "tests/harness.mm",
    "-framework", "Foundation", "-framework", "Security", "-o", binary]);
  const child = spawn(binary);
  let output = "";
  child.stdout.on("data", (chunk) => (output += chunk));
  try {
    await new Promise((r) => setTimeout(r, 1500));
    assert.deepEqual((await call("GET", "/v1/handshake"))[1].unlocked, false);
    assert.equal((await call("POST", "/v1/message", { type: "togglePlay" }))[0], 403);
    const refused = {
      "another key": pass({}, pair().privateKey),
      "no bandmate": pass({ capabilities: ["producer.assistant"] }),
      expired: pass({ graceUntil: new Date(Date.now() - 1000).toISOString() }),
      "other issuer": pass({ iss: "agent-one-local" }),
      "from the future": pass({ issuedAt: new Date(Date.now() + 3.6e6).toISOString() }),
      garbage: "a1ent1.x.y",
    };
    for (const [name, value] of Object.entries(refused)) {
      assert.equal((await call("POST", "/v1/session", { pass: value }))[0], 403, name);
    }
    assert.equal((await call("POST", "/v1/session", { pass: pass() }, { origin: "https://evil.example" }))[0], 403);
    assert.equal((await call("GET", "/v1/handshake", null, { host: "evil.example" }))[0], 403);
    assert.equal((await call("POST", "/v1/session", { pass: pass({ plan: "vip", capabilities: ["core.office", "bandmate.studio"] }) }))[0], 200, "All Access");
    assert.equal((await call("POST", "/v1/session", { pass: pass() }))[0], 200);
    assert.equal((await call("POST", "/v1/message", { type: "togglePlay" }))[0], 200);
    await new Promise((r) => setTimeout(r, 300));
    assert.equal(output, "message togglePlay\n");
  } finally {
    child.kill();
    rmSync(dir, { recursive: true, force: true });
  }
});
