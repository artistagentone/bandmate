# Bandmate

Plays along with you on an Apple Silicon Mac. Built from Google's open
[Magenta RealTime 3](https://github.com/magenta/magenta-realtime), with the Bandmate screen and a
local connection to Agent One. It plays only for an Agent One account with the Bandmate add-on.

`apply.py <magenta-realtime checkout>` applies the changes; `.github/workflows/build.yml` builds
and checks them. `node --test tests/bridge.test.mjs` tests the connection and the lock on any Mac.

There is no public download yet.
