# Moving your data

Export and import are behind the gear at the top right. Export all data makes one file with your record, the wars, the raids, the wishlists, the last item that was read, the name template, the sections, the notification settings, the keyboard settings and the calibration. Import data reads such a file. It also reads a list of ranks with one line for each day, written as `Date;Global;Regional;Competitive`, for example `2025-03-01;7000;300;1200`. The file wins: its settings replace the app's, and where the app and the file have the same day, the file's values are taken. Wishlists and raids in the file are added to those in the app. The last item is taken from the file only if it was read later than the one in the app. When that would remove or replace a calibration or values of a day, the app says what and asks first. A list of ranks changes only the ranks of a day, and keeps its other values.

Deleting the app deletes its data, so export first if you want to keep it.

If the app cannot read one of your saved files, the page that belongs to it says so at the top: Raids, War, Player Record or Wishlists. Tap the row to share the old file or to remove it. The app starts a new file and keeps the old for 90 days. If the row has no date and does not open, the app cannot read the file right now and saves nothing to it. The export then leaves that file out.
