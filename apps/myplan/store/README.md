# myPlan in the App Store and Google Play

Use the [Indonesian and English texts](listing.json) for both stores. The name on the device stays **myPlan**. Google Play takes `short`; the App Store takes `subtitle`, `promo` and `keywords`. Both take `description`. The `captions` are the titles of the screenshots.

The texts speak to worship leaders, musicians, speakers and the media team. For now a team administrator gives access through a connected FaithFlow directory, and an Indonesian phone number is needed. Check this statement again when churches can register by themselves.

## Access for reviewers

1. In App Store Connect, turn on **Sign-in required**. Fill in the user name and password from the private Apple file. Copy the [Apple notes](review-apple.txt) to **Notes**.
2. In the Play Console, open **App access** and mark the access as restricted. Add instructions with the name **Worship planner demo**. Fill in the user name and password from the private Google file. Copy the [Google instructions](review-google.txt) to the extra information.
3. Use `number` exactly as stored: the prefix +62 is already on the screen. Enter `code` in the password field. Keep both only in the private fields, and leave them out of screenshots.
4. Test each pair on the package that you submit. Open **Sunday Worship** and **Preview service**. Check that the lyrics of **Light at the Window** appear in the second part. Sign out through **Account**. The same code still works after the session ends.

The sample accounts use invented data, separate for each store. A reviewer can prepare a service while the presentation computer is off. Sending to a real device, access to other booths and administrator rights are not available. The reviewer notes name the sample account and the way to sign in. If Apple asks about distribution, describe the approval by the team and the current scope exactly.

## Manage the demo access

The operator of the gateway runs [review-account.py](../scripts/review-account.py) after the schema `plan_demo` exists. Use the database and church id of that service. Load `MP_GATEWAY_KEY` through the same private environment as the service. Never print secrets to a log or store them in git. Keep the output in a private folder outside the web root.

```sh
python3 scripts/review-account.py create apple --database "$DB" --church "$CHURCH" --output "$PRIVATE/apple.json"
python3 scripts/review-account.py create google --database "$DB" --church "$CHURCH" --output "$PRIVATE/google.json"
```

Each store gets one random numeric alias, one code of four digits and one sample workspace. The gateway stores only a keyed hash of them. Access control ties the session to one demo workspace. Other registered numbers keep the normal one-time code. The account works from any place, and a demo session ends after 12 hours. Keep the access during the first review and later updates.

To revoke access, run the script with `revoke` for that store, without `--output`. Its sessions and account end too. For new credentials, create an account with a new file name and update the private fields of the store.

Before you submit, check that the support link, privacy policy, contact address and data declaration fit the myPlan service. Nothing here publishes a change to a store.

- [Apple App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/#app-completeness)
- [Reviewer access on Google Play](https://support.google.com/googleplay/android-developer/answer/15748846?hl=en)
- [Version information in App Store Connect](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information/)
- [Google Play metadata](https://support.google.com/googleplay/android-developer/answer/9859152?hl=en)
