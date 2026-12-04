# DigiLocker App Link for Gadidost Partner

After a user taps **Allow**, DigiLocker sends them to
`https://apigadidosti.asynk.in/kyc/digilocker/return`. Android only opens that
link in an app if the backend lists the app in
`https://apigadidosti.asynk.in/.well-known/assetlinks.json`.

The live file only lists `com.gadidost.play`. Replace it with
[`assetlinks.json`](assetlinks.json) from this folder. That file keeps the
client entry exactly as it is and adds `com.gadidost.partner` with:

- `BA:A3:BE:08:…:CF:23`: upload key (`gadidost-upload`)
- `01:79:0D:9D:…:A9:96`: local debug key (for `flutter run` builds)

Serve it as `application/json` over HTTPS, with no redirect.

**After you create the Gadidost Partner app in Play Console**, open
*Test and release → App integrity → App signing*, copy the **App signing key
certificate SHA-256**, and add it to the `com.gadidost.partner` list.
Builds installed from the Play Store are signed with that key, so without it
the link opens in the browser instead of the app. Add the same key's SHA-1
and SHA-256 to the Firebase app `gadidost partner (android)`, and its SHA-1
to a new Android OAuth client in the SSK Logistics project.
