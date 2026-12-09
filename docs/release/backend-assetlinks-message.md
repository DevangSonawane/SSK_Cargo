Hi team,

The DigiLocker deep link in the **Gadidost Partner** app (from the Play Store) opens in the browser instead of the app. Android App Link verification fails because our `assetlinks.json` doesn't include Google Play's **app signing key** for the partner app. Apps installed from Play are signed with that key, not with our upload key.

**What to change**

File served at: `https://apigadidosti.asynk.in/.well-known/assetlinks.json`

In the `com.gadidost.partner` entry, add these 3 SHA-256 fingerprints. Keep the 2 that are already there:

```
FE:7E:4E:8E:EA:B9:9D:93:3E:AA:16:03:E8:40:05:EB:01:49:69:EA:DB:95:70:95:CB:89:36:FF:7C:5D:BA:29
B7:45:D5:30:AB:62:BE:B4:5C:62:81:86:62:A6:52:72:36:17:75:3D:DE:51:3C:30:52:B1:63:E8:B1:19:16:67
F3:59:55:26:3C:74:A2:9E:7C:1D:02:61:93:4A:0D:4C:33:24:44:A2:B3:D3:69:E9:CA:3A:33:C1:DE:01:EC:01
```

Full file to serve (the `com.gadidost.play` entry is unchanged):

```json
[
  {
    "relation": ["delegate_permission/common.handle_all_urls"],
    "target": {
      "namespace": "android_app",
      "package_name": "com.gadidost.play",
      "sha256_cert_fingerprints": [
        "6A:EC:7D:2E:54:0E:67:78:C9:9B:D2:4B:C0:32:36:25:DF:DA:AB:71:47:FA:6D:89:4F:EF:EA:BA:94:6D:F9:BD",
        "9F:C0:FF:E1:36:5E:F3:72:50:40:44:02:B4:35:60:80:EA:52:9A:B3:80:B1:7B:E7:FA:62:81:FD:21:5F:99:B8",
        "9D:AA:B2:79:0E:E4:E8:19:AB:3A:90:01:39:1F:D4:F7:E6:1D:27:1F:39:ED:E5:62:73:04:63:E5:48:5E:EF:B8"
      ]
    }
  },
  {
    "relation": ["delegate_permission/common.handle_all_urls"],
    "target": {
      "namespace": "android_app",
      "package_name": "com.gadidost.partner",
      "sha256_cert_fingerprints": [
        "FE:7E:4E:8E:EA:B9:9D:93:3E:AA:16:03:E8:40:05:EB:01:49:69:EA:DB:95:70:95:CB:89:36:FF:7C:5D:BA:29",
        "B7:45:D5:30:AB:62:BE:B4:5C:62:81:86:62:A6:52:72:36:17:75:3D:DE:51:3C:30:52:B1:63:E8:B1:19:16:67",
        "F3:59:55:26:3C:74:A2:9E:7C:1D:02:61:93:4A:0D:4C:33:24:44:A2:B3:D3:69:E9:CA:3A:33:C1:DE:01:EC:01",
        "BA:A3:BE:08:29:3C:CB:AA:8D:B7:29:D6:5F:76:80:17:4F:15:8B:2B:C6:49:21:4A:4C:02:DB:B8:5D:20:CF:23",
        "01:79:0D:9D:1C:66:13:67:0A:6B:54:02:B2:AE:BE:D0:9F:0B:0A:D3:46:78:5F:0C:B5:47:33:0B:16:BC:A9:96"
      ]
    }
  }
]
```

**Requirements (already met today, please keep them):**
- Served over HTTPS with `Content-Type: application/json`, status 200
- No redirects on `/.well-known/assetlinks.json`
- Publicly accessible (no auth)

**How to check after deploying:**
1. Open https://digitalassetlinks.googleapis.com/v1/statements:list?source.web.site=https://apigadidosti.asynk.in&relation=delegate_permission/common.handle_all_urls and confirm the 3 new fingerprints appear for `com.gadidost.partner`.
2. On a phone with the Play Store version installed, run:
   `adb shell pm verify-app-links --re-verify com.gadidost.partner`
   then `adb shell pm get-app-links com.gadidost.partner`. It should show `apigadidosti.asynk.in: verified`.

No app update is needed. Android re-checks the file when the app is installed or updated, and the adb commands above force a re-check.

Thanks!
