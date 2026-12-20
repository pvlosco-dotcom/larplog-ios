# LARPLOG for iPhone: setup

After a one-time setup on any Windows PC or Mac, LARPLOG moves the iPhone's location with **only the iPhone**: no cable, no computer. It works like a VPN app: you switch on LocalDevVPN, open LARPLOG, pick a place, done.

> **Warning:** Snapchat and some other apps can lock accounts that use a simulated location. Use it at your own risk.

## What you need

- iPhone on **iOS 17.4 or newer**.
- Wi-Fi when you start a location (LocalDevVPN needs it to start).
- A Windows PC or Mac **once**, with a USB cable, for steps 1 and 2. A friend's computer is fine.

## One time, on a computer (about 15 minutes)

1. **Install SideStore on the iPhone.** Download **iloader** from <https://github.com/nab138/iloader>, plug in the iPhone, sign in with your Apple ID and install SideStore. iloader also sets SideStore's own pairing file.
2. **Make LARPLOG's pairing file.** Open **LARPLOG Desktop** (START-LARPLOG.bat), plug the iPhone in, unlock it and click **MAKE PAIRING FILE**. Tap **Trust** on the iPhone if it asks. The file `LARPLOG-pairing.plist` lands on your Desktop.
   - Keep this file private. It gives access to the iPhone.
   - Without LARPLOG Desktop: `pip install pymobiledevice3`, then `pymobiledevice3 lockdown pair`, `pymobiledevice3 lockdown wifi-connections on` and `pymobiledevice3 lockdown save-pair-record LARPLOG-pairing.plist`.
3. **Send the pairing file to the iPhone**: email it to yourself, put it in iCloud Drive, or send it in a chat to yourself. Save it to the Files app.

## On the iPhone

4. **Install LARPLOG**: open `LARPLOG.ipa` in SideStore (＋ button).
5. **Turn on Developer Mode**: Settings › Privacy & Security › Developer Mode › On. The iPhone restarts; tap **Turn On**.
6. **Install LocalDevVPN** from the App Store: <https://apps.apple.com/app/id6755608044>. Open it and tap **Connect**. It only routes traffic to the iPhone itself, nothing leaves the phone.
7. Open **LARPLOG › SETUP › Import pairing file** and pick `LARPLOG-pairing.plist`.
8. Tap **Test connection**. The first test downloads Apple's developer tools (about 20 MB) and loads them onto the iPhone.

## Every day

1. Wi-Fi on, open LocalDevVPN, tap Connect.
2. LARPLOG › LOCATION LARP › pick a city and spot (or search, or tap the map) › **TELEPORT**, or **DAY OUT** for a realistic day (café › mall › sights › dinner, walking and driving between them).
3. Tap **Minimize** and use your phone normally. Tap **STOP** to go back to your real location.

## Good to know

- The fake location ends when LocalDevVPN disconnects, Wi-Fi drops, or the iPhone restarts. Start it again in LARPLOG.
- SideStore apps must be refreshed every 7 days (free Apple ID). SideStore does it from the iPhone while LocalDevVPN is connected.
- If LARPLOG says the iPhone doesn't accept the pairing file, make a new one (step 2). This happens after "Reset Location & Privacy" or a full reset.
