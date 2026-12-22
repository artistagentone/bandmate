// pass.mjs <key.json> <pass.txt>: a throwaway key pair and a pass signed with it.
import { generateKeyPairSync, sign } from "node:crypto";
import { writeFileSync } from "node:fs";
const { publicKey, privateKey } = generateKeyPairSync("ec", { namedCurve: "P-384" });
const { x, y } = publicKey.export({ format: "jwk" });
writeFileSync(process.argv[2], JSON.stringify({ x, y }));
const part = Buffer.from(JSON.stringify({ v: 1, typ: "entitlement", kid: "test", alg: "ES384",
  iss: "https://accounts.artistagent.one", aud: "agent-one-desktop", capabilities: ["bandmate.studio"],
  issuedAt: new Date().toISOString(), graceUntil: new Date(Date.now() + 6 * 3.6e6).toISOString() })).toString("base64url");
const mark = sign("sha384", Buffer.from(part), { key: privateKey, dsaEncoding: "ieee-p1363" }).toString("base64url");
writeFileSync(process.argv[3], JSON.stringify({ pass: `a1ent1.${part}.${mark}` }));
