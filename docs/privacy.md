# Privacy

Last updated 1 January 2027.

I make Goggles (Orna Goggles). The app has no account, no server of mine, no ads, no analytics and no third-party SDKs. What it reads is worked on and kept on your phone. I get nothing from it unless you send it to me.

## What the app reads

- While a capture runs, which you start, iOS hands the app pictures of the screen until you stop it. That is whatever the screen shows, also other apps and their notifications. The app takes no sound and does not use the microphone or the camera. The text is recognised on the phone, by Apple's own text recognition.
- From screenshots, the app sees the pictures you pick and nothing else in your photo library.
- It reads the files you import, such as an export or a wishlist.
- It asks for your approximate position only if you turn on saving the place of a measurement. The position is rounded to a hundredth of a degree and saved with your player record.
- The keyboard reads the text around the cursor in the field you type in, for capital letters, full stops and spelling corrections. It does not save what you type. The calibration in the app saves how far from each key's centre your touches land (a build run from Xcode also keeps the touches of the calibration text in a file). The keyboard has no network code and works without Full Access, which it asks for only for haptics.

## What is kept on the phone

- Your player record and its banner, and the place if you chose that.
- Kingdom wars, with the names and levels of the players in them. If you use Fetch names, also the member lists from that page.
- Your raids, your wishlists and what you have scanned on them, and the last item read.
- Your settings, the keyboard calibration, the address you typed under Fetch names, and the text of the last 40 notifications the app sent, so that it does not read its own notifications as part of the game.

All of it stays until you remove it or delete the app. If you back up your phone, to iCloud or to a computer, these files go into the backup too, the diagnostics included.

## Diagnostics

**Save diagnostics** is off until you turn it on. While it is on, the app saves a log of what it and the keyboard do, every notification as it was worded, and the system's reports of the app's crashes and hangs. The notifications can name items, lists and other players.

**Also save the text of the screen** adds all the text on the screen, from any app, and the five latest pictures of it. That can include names, chat, messages and anything else you had open.

The log and the text are capped at about 10 MB each, and old lines go first. There is no time limit. Turning the second switch off removes the text and the pictures. **Remove the log and the frames** removes the log, the text, the pictures and the reports. Without Full Access the keyboard keeps a small log of its own that the button cannot reach; deleting the app removes it.

## What leaves the phone

Only what you send, and one request you ask for:

- Fetch names, under War, downloads the page whose address you entered. The site that holds it sees the request as it would any visit from an app, with your IP address and the name and version of the app. Nothing the app has read is sent.
- Sharing a war picture or table or a wishlist, Export all data and Share the debug log all open the system's share sheet, and you choose where the file goes. The export holds your record, the place, the wars with other players' names and the rest of what is listed above. The debug log is not cleaned: look through it before you send it.
- Links you tap in the app open outside it, under that site's own policy.

If you use a TestFlight or App Store build, Apple may give me crash reports and usage figures, as set in your phone's privacy settings. If you write to me or send TestFlight feedback, I get what you send.

## Removing your data

You can remove wars and single pairs, raids, wishlists, values of your record, the calibration and the diagnostics in the app. A pair you remove from a war is remembered, so that a later reading does not bring it back. If the app has ever joined two saved entries of the same war, it also keeps a copy of the wars file from before that, which removing a war does not change. Deleting the app deletes what it keeps on the phone. It does not delete files you have shared or saved elsewhere, or old backups. Stopping the capture, in the app or from iOS, ends the reading of the screen. Notifications and location access can be turned off in iOS Settings.

The app sends me none of your data, so I have nothing to delete on my side, except what you have sent me yourself. Ask, and I will delete it.

## Contact

goggles.gomi.app@gmail.com

Goggles is a fan project and is not affiliated with Northern Forge Studios.
