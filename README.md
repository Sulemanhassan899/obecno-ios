# Obecno Employee (Native iOS / SwiftUI)

Standalone SwiftUI employee client for Obecno. Matches the Flutter/Android employee side against `https://app.obecno.com/api/v1`.

## Requirements

- Xcode 16+ / iOS 17+
- Apple Silicon or Intel Mac

## Open & run

```bash
cd obecno-ios-employee
open ObecnoEmployee.xcodeproj
```

Select an iPhone simulator and Run.

Regenerate the Xcode project after adding Swift files:


Obecno iOS - Install on a real iPhone
====================================

Simple step-by-step guide for anyone who can open this GitHub repo.

Repo: https://github.com/Sulemanhassan899/obecno-ios

This app is a native iPhone app (Swift). You install it from a Mac with Xcode.
You do not publish it to the App Store. You put a test copy on your own phone.


WHAT YOU NEED
-------------

- A Mac
- An iPhone with iOS 17 or newer
- A USB cable that can transfer data (some cheap cables only charge)
- Internet
- A GitHub account that can open the repo (the repo is public, so any GitHub account works)
- An Apple ID. A free Apple ID is enough for testing on your own phone
- An Obecno login (email and password). Ask the person who invited you

Check the iPhone version: Settings > General > About > iOS Version.


PART 1 - INSTALL THE TOOLS ON THE MAC
-------------------------------------

Do this once.

Step 1. Install Git

Git downloads the project from GitHub.

1. Open Terminal: press Command + Space, type Terminal, press Enter
2. Type this and press Enter:

   git --version

If you see a version number, Git is already installed. Go to Step 2.

If macOS asks to install command line tools, click Install and wait.

If Git is still missing, install it from https://git-scm.com/downloads


Step 2. Install Xcode

Xcode is Apple's app for opening and installing iPhone apps.

1. Open the App Store on the Mac
2. Search for Xcode
3. Click Get / Install
4. Wait until it finishes. This download is large
5. Open Xcode once
6. Accept the license and let it install extra components

This project needs Xcode 16 or newer.


Step 3. Point the Mac at Xcode

In Terminal, run these two commands. Enter your Mac password if asked.

   sudo xcode-select --switch /Applications/Xcode.app/Contents/Developer
   sudo xcodebuild -runFirstLaunch

Then check:

   xcodebuild -version

You should see Xcode 16 or a higher number.


PART 2 - DOWNLOAD THE PROJECT
-----------------------------

Pick one option.

Option A - Clone with Git (recommended)

1. Open Terminal
2. Go to Desktop:

   cd ~/Desktop

3. Copy the repo:

   git clone https://github.com/Sulemanhassan899/obecno-ios.git

4. Open the project folder:

   cd obecno-ios

If GitHub asks you to sign in, use the account that can open the repo.


Option B - Download a ZIP (no Git)

1. Open https://github.com/Sulemanhassan899/obecno-ios
2. Click the green Code button
3. Click Download ZIP
4. Unzip the file
5. The folder is usually named obecno-ios-main


PART 3 - OPEN THE PROJECT IN XCODE
----------------------------------

1. In Finder, open the project folder (obecno-ios or obecno-ios-main)
2. Double-click ObecnoEmployee.xcodeproj

Or in Terminal, from the project folder:

   open ObecnoEmployee.xcodeproj

Xcode opens the Obecno Employee app.

You can also open Xcode first, then choose File > Open and pick ObecnoEmployee.xcodeproj.


PART 4 - SIGN THE APP WITH YOUR APPLE ID
----------------------------------------

Apple only installs an app on a real iPhone if the app is signed with an Apple ID.

1. In the left sidebar of Xcode, click the blue ObecnoEmployee project icon
2. Under TARGETS, click ObecnoEmployee
3. Open the Signing & Capabilities tab
4. Turn on Automatically manage signing
5. Next to Team, choose your Apple ID

If your Apple ID is missing:

1. Open Xcode > Settings (or Preferences)
2. Open Accounts
3. Click +
4. Sign in with your Apple ID
5. Go back to Signing & Capabilities and choose that Apple ID as Team

If Xcode says the bundle id com.obecno.app is not available:

1. Stay on Signing & Capabilities
2. Change Bundle Identifier to something unique, for example com.yourname.obecno

Wait a few seconds. Xcode creates a signing profile for your phone.




Step 1. Connect the phone

1. Plug the iPhone into the Mac with the USB cable
2. Unlock the iPhone
3. If the phone asks Trust This Computer?, tap Trust
4. Enter the phone passcode


Step 2. Turn on Developer Mode

Needed on iOS 16 and newer. This app needs iOS 17, so this step applies.

1. On the iPhone, open Settings > Privacy & Security
2. Scroll down and tap Developer Mode
3. Turn Developer Mode on
4. Restart the iPhone when asked
5. After restart, unlock the phone and tap Turn On

If Developer Mode is missing, keep the phone connected, go to Part 6, try Run once, then look in Settings again.


Step 3. Confirm Xcode can see the phone

At the top of Xcode, next to the play button, open the device menu.

Choose your iPhone by name, for example Hassan's iPhone.

If the phone is missing:

- Unlock the phone
- Tap Trust if asked
- Unplug and plug the cable again
- Try another USB port or cable
- In Xcode, open Window > Devices and Simulators and check that the phone appears


PART 6 - INSTALL AND OPEN THE APP
---------------------------------

1. Keep the iPhone selected at the top of Xcode
2. Click the Play button (or press Command + R)
3. Wait. The first build can take several minutes
4. Keep the phone unlocked

When the build finishes, the Obecno app opens on the iPhone.


If the phone shows Untrusted Developer

1. On the iPhone, open Settings > General > VPN & Device Management
2. Tap your Apple ID
3. Tap Trust
4. Open Obecno on the home screen

A free Apple ID can keep this test app on the phone for about 7 days.
After that, connect the phone and press Play in Xcode again.


PART 7 - ALLOW PERMISSIONS AND SIGN IN
--------------------------------------

When the app asks, allow:

- Location (needed for office check-in)
- Notifications
- Motion & Fitness if asked
- Camera or Photos if you set a profile picture

Then sign in with the Obecno account you were given.

The app talks to https://app.obecno.com. The phone needs internet.


COMMON PROBLEMS
---------------

git: command not found
  Install Git, then open a new Terminal window

Xcode is missing or old
  Install Xcode 16 or newer from the App Store

Phone not in the Xcode device list
  Unlock the phone, tap Trust, use a data cable, try another port

Signing error / Failed to register bundle identifier
  Choose your Apple ID as Team. If needed, change Bundle Identifier to a unique name

Developer Mode is missing
  Connect the phone, press Play once, then check Settings > Privacy & Security again

App installs but will not open
  Trust the developer in Settings > General > VPN & Device Management

App opens, login fails
  Check phone internet. Confirm the email and password

First build is very slow
  Normal. Later builds are faster

App disappears after about a week
  Free Apple ID limit. Connect the phone and press Play in Xcode again


SHORT PATH (AFTER TOOLS ARE INSTALLED)
--------------------------------------

   cd ~/Desktop
   git clone https://github.com/Sulemanhassan899/obecno-ios.git
   cd obecno-ios
   open ObecnoEmployee.xcodeproj

Then in Xcode:

1. Set Team to your Apple ID
2. Connect and unlock the iPhone
3. Turn on Developer Mode
4. Select the iPhone
5. Press Play


PROJECT FACTS
-------------

App name on the phone : Obecno
Xcode project file    : ObecnoEmployee.xcodeproj
Version               : 1.1.0
Bundle id             : com.obecno.app
iPhone minimum        : iOS 17
Mac tool              : Xcode 16 or newer
API server            : https://app.obecno.com
