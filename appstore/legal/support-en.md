# KAP Support

**App:** "KAP скорость трафика" (English store name: "KAP Speed and Ping") for iPhone and iPad. The app's interface is in Russian.

To report a problem or make a suggestion, use the project's issue tracker: <https://github.com/samjan190799-cmyk/NetPulse/issues>. Please include your iPhone model, iOS version, app version (Settings → "About the app") and what exactly went wrong; a screenshot helps.

## Frequently asked questions

**Why does the speed in the app differ from other speed testers?** Speed is measured through Cloudflare servers and depends on your network at the moment of measurement: line load, Wi-Fi or cellular, distance to the server. For comparison, measure several times in a row in the same place.

**Why does the app need location?** Only to record a route, when you tap "Record route". Coordinates stay on the device. All other features work without location.

**Will recording continue if I close the app?** Not by default. If you turn on "Settings" → "Route recording" → "Keep recording after the app is closed" and grant "Always" access, then while a recording is in progress iOS may relaunch the closed app when you have moved about half a kilometre. The relaunch is up to iOS and its timing is not guaranteed; the route will have a gap, and the Dynamic Island is not updated after the app is closed.

**How can I tell whether my connection keeps dropping?** "Tools" → "Stability test": choose 5, 15, 30 or 60 minutes and tap "Start test". Once a second the app checks several servers and shows losses, latency, jitter and outages. On Wi-Fi the test also checks your router, so you can see whether the connection is lost up to the router (a Wi-Fi problem) or beyond it (probably your provider). On iOS 26 and later you can minimise the app: iOS keeps the test running and shows its progress in its own window. On earlier versions do not minimise the app or lock the screen.

**What is the "Refresh" button on the island?** When iOS puts the minimised app to sleep, the island shows old numbers. Tap "Refresh": the app takes a fresh measurement and updates the island. After three minutes the island marks the data as outdated again.

**What does the "Refresh" button in a widget do?** One tap checks the connection and loss and measures speed, without opening the app. While it runs, the widget shows a pulsing line. The speed measurement downloads a few tens of megabytes, also on cellular.

**What is "Trip" mode?** While you record a route, the app looks at your earlier routes and warns you if the connection was weak ahead on the way. It is on by default and can be turned off in "Settings" → "Route recording". It uses only your own recordings.

**Why do I see ads?** The free version shows ads from the Yandex Advertising Network. The PRO subscription turns them off. You can refuse tracking in iOS "Settings" → "Privacy & Security" → "Tracking"; the ads will stay but will be less personalised.

**How can I make the battery last longer?** Turn on "Settings" → "Battery saver": the app polls the network and updates the island less often, records the route less often and more coarsely, does not measure speed on a route and does not draw zones on the map. Turn it off and everything works as usual.

**Does the app have mobile-operator coverage data?** No. The map shows only what your phone measured where you have been.

**How can I delete saved data?** Routes: "My routes" → "Delete". Traffic history: "Settings" → "Reset traffic history". Deleting the app erases everything.

**The app does not detect the network's DNS servers or devices' MAC addresses — is that a bug?** No: iOS does not give apps such information.
