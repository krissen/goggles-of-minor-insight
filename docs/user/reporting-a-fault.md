# Recording a fault for a report

The app can save a debug log of what it does and share it as one zip. Both switches and the button are on the Diagnostics page, behind the gear.

1. Turn on **Save diagnostics**. If the fault is about what the app read, also turn on **Also save the text of the screen**, which saves the text of everything on the screen and the latest pictures of it.
2. Tap **Remove the log and the frames**, so that the file holds only this try.
3. Start the capture, do the thing that fails, and stop the capture. Stopping before you share keeps later screens out of the text and the pictures.
4. Return to the Diagnostics page and tap **Share the debug log**.
5. Before you post the zip in a public place, open it and look through it, pictures included. The file is not cleaned. It can hold your name and other players' names, kingdom names, chat and notifications from other apps. The log also holds every notification the app has sent, with item names and the names of your lists.

The zip holds what is saved: `log.txt`, `screen.txt` and up to five pictures where the second switch was on, `keyboard-log.txt` where the keyboard has Full Access, and the system's reports of the app's crashes and hangs. Turning the second switch off removes the text and the pictures.

If the app crashed or froze, do not remove the log first. Open the app again with **Save diagnostics** on and then share. The system decides when a report of a crash or a hang is made and handed to the app, so a zip may lack one.

To reach the developer, open About, last behind the gear. It also shows the version; a tap copies it with the build, to paste into a report.
