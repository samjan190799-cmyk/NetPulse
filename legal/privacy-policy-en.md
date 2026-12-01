# KAP Privacy Policy

**App:** "KAP скорость трафика" (English store name: "KAP Speed and Ping") for iPhone and iPad (identifier `com.samvel.netpulse`)
**Effective from:** October 8, 2026
**Contact the developer:** the project's issue tracker — <https://github.com/samjan190799-cmyk/NetPulse/issues>

The app measures the quality of your internet connection. Below is which data it uses, where it is stored and who may receive it. The app's interface is in Russian; button names are given below in English with the Russian label where it helps.

## 1. What is stored only on your device

- history of speed, latency and jitter measurements;
- results of stability tests: losses, latency, outages (the last 20 tests);
- recorded routes: the device position, time and network quality at each point;
- data usage tracking, the limit and the app settings.

The app has no account and no server of its own: we do not receive or see this data. Routes are excluded from backups. You can delete data in the app itself: routes — "My routes" → "Delete"; traffic history — "Settings" → "Reset traffic history". Deleting the app erases all local data.

## 2. Location

The position is requested only when you tap "Record route", in the "While Using the App" mode. It is needed to draw the route and show on the map where the network was good, weak or dropped. Coordinates are stored on the device and are not sent anywhere or passed to third parties. You can stop recording at any time with "Stop and save", and withdraw the permission in iOS "Settings" → "Privacy & Security" → "Location Services".

If you yourself turn on "Keep recording after the app is closed" in the app settings (off by default), the app asks for "Always" access. Then, while a route is being recorded, iOS may relaunch the closed app when the phone has moved about half a kilometre, and the recording continues in the same route. This is the only thing "Always" access is needed for: without that setting the app does not request it, and when recording is stopped nothing is tracked.

"Trip" mode (on by default, can be turned off in "Settings" → "Route recording") compares your position during recording with your own saved routes to warn you that the connection was weak ahead earlier. Everything is calculated on the device and sent nowhere; the mode collects no new data.

## 3. Internet requests needed for operation

To measure the network, the app contacts publicly available servers. They see the IP address of your connection (like any website) and work under their own rules:

- speed measurement — Cloudflare servers (`speed.cloudflare.com`), with `httpbin.org` as a fallback for upload;
- detecting the external IP address and provider — `ipapi.co`, `api.ipify.org`, `icanhazip.com`, `1.1.1.1` (Cloudflare);
- latency checks — TCP connections to public servers (for example Cloudflare and Google) and AWS cloud regions;
- the stability test, which you start yourself, makes such connections once a second to public DNS servers (Cloudflare, Google, Quad9) and, on Wi-Fi, to your router; this is about 5 MB per hour, and the result stays on the device;
- DNS comparison — requests to public DNS servers (Cloudflare, Google, Quad9, Yandex DNS and others from the list in the app);
- the search for devices on your home network works only inside your network; no data leaves it.

## 4. AI audit

The AI audit works entirely on the device: measurements are sent nowhere, and the app uses no external AI services. The app does not ask for microphone access or speech recognition.

## 5. Ads, analytics and tracking

Version 1.0 did not show ads. Starting with version 1.1, the free version of the app shows ads from the Yandex Advertising Network (Yandex Mobile Ads SDK): a banner at the bottom of the screen and, from time to time, a full-screen ad after a speed measurement. PRO subscribers see no ads.

**What the ad network receives.** To show an ad, the SDK sends to Yandex servers information about the device and the app (device model and system version, language, time zone, IP address, app identifier), data about ad impressions and taps, and technical information about the SDK's operation, including crashes. If you allow tracking in the iOS system prompt, the SDK also receives the advertising identifier (IDFA): it is used to choose more relevant ads and not to repeat the same ones. If you decline, ads are shown without the identifier and the app works the same.

**What the ad network does not receive.** The app does not pass it your location (location is used only by the route map and stays on the device), nor your saved routes, speed measurements, traffic history or other app data.

**How to opt out.** You can refuse tracking in the prompt at the first launch or later in "Settings" → "Privacy & Security" → "Tracking". You can turn ads off completely by subscribing to PRO.

How the ad network processes this data is governed by Yandex's documents: https://yandex.ru/legal/confidential/. The app uses no other analytics services except the one built into the ad SDK.

## 5.1. KAP PRO subscription

Some features (speed in the Dynamic Island, the game HUD and the deep AI audit) are part of the paid KAP PRO subscription. The subscription is purchased and charged by the App Store: only Apple receives the payment details, we do not see them. The app learns from the App Store only one thing: whether the subscription is active. The subscription terms are shown in the purchase window; you can cancel it in your Apple ID settings.

## 6. Children

The app is not aimed at children and does not collect information about users' age.

## 7. Changes to this policy

A new version is published on this page with a new date. If you have no questions, nothing is required from you; if you do, write to us through the issue tracker, the link is at the top.
