# Bug-Lizzer Planning for iPhone

This is a native SwiftUI version of the Bug-Lizzer Planning Kitchen. It uses the **same Supabase project** as the web app, so the household, recipes, plans, prices and activity are all shared. Anything done on the phone shows up on the website, and the other way around.

It's built with [xtool](https://github.com/xtool-org/xtool), so no Mac is needed.

## What's in it

| Tab | What it does |
| --- | --- |
| **Plan** | Shows one week at a time. Add recipes to days, mark them cooked (swipe right), move them to another day, or remove them. |
| **Shop** | The shopping list for that week, grouped by the day each item is first needed. Tick off what you already have, and see Fairway prices with a total. Tap a price to edit it. |
| **Recipes** | The recipe box. Tap **+** and paste a link to add a recipe. You can search, filter New/Past/Planned, and sort. Open a recipe to plan it, log "Made it today", switch it between New and Past, or remove it. |
| **Ingredients** | Three views: **Most used** (only counts planned or cooked meals) with prices, **Use it up** (pick what's in the fridge and see matching recipes), and **Discover** (new recipes that reuse what you already buy). |
| **Household** | Your account, members (admins can approve or remove people), who cooked what, and the activity feed. |

The app follows the same rules as the website. Only links the household adds are used, nothing is preloaded, and only the title, photo and ingredient names are kept, with a link back to the original recipe.

## One setting to change in Supabase first

The website signs people in with an emailed **link**. A link can't sign anyone into the app, so the app asks for the **code** from that same email instead. By default, Supabase's email doesn't include a code.

In Supabase, go to **Authentication → Emails → Magic Link** and add this line to the template:

```
<p>Or type this code in the app: <b>{{ .Token }}</b></p>
```

The link in the email keeps working for the website.

## Building it on Windows

You only need to do this once.

1. **Install WSL.** Open PowerShell as Administrator and run `wsl --install`, then restart. Ubuntu opens and asks you to create a username.
2. **Install USB passthrough.** In PowerShell (Admin), run `winget install usbipd`. This lets WSL see your iPhone.
3. **Install Swift 6.3 or newer in Ubuntu.** Follow the Linux instructions at https://www.swift.org/install/linux/ (the `swiftly` installer).
4. **Install the iPhone tools in Ubuntu:**
   ```
   sudo apt-get install -y usbmuxd libimobiledevice-utils
   ```
5. **Install xtool in Ubuntu:**
   ```
   curl -fL "https://github.com/xtool-org/xtool/releases/latest/download/xtool-$(uname -m).AppImage" -o xtool
   chmod +x xtool && sudo mv xtool /usr/local/bin/
   ```
6. **Download Xcode.** Sign in at https://developer.apple.com/download/all/ with your Apple ID and download the latest **Xcode .xip**. It's large, roughly 3–4 GB.
7. **Run `xtool setup`.** Sign in with your Apple ID (option 1, "Password", if you don't have a paid developer account), then give it the path to the `.xip`. In WSL, your Windows Downloads folder is `/mnt/c/Users/<you>/Downloads`.

## Putting it on an iPhone

1. Plug the iPhone in with a cable and tap **Trust** on the phone.
2. In PowerShell (Admin), connect the phone to WSL:
   ```
   usbipd list                     # find the "Apple Mobile Device" BUSID
   usbipd bind --busid <BUSID>     # first time only
   usbipd attach --wsl --busid <BUSID>
   ```
3. In Ubuntu, from this folder:
   ```
   xtool dev
   ```
   This builds the app, signs it and installs it.
4. The first time only: on the iPhone, go to **Settings → General → VPN & Device Management**, trust your Apple ID, and turn on **Developer Mode** if it asks.

**With a free Apple ID**, the app stops opening after 7 days. Plug the phone in and run `xtool dev` again to renew it. A **paid developer account** ($99/year) removes the 7-day limit and lets you send it to the household through TestFlight.


## TestFlight (how the household installs it)

GitHub builds the app on a Mac in the cloud on every change (`.github/workflows/build.yml`). With these four
repository secrets set (GitHub → this repo → Settings → Secrets and variables → Actions), each build on `main`
also goes to TestFlight, and both iPhones update over the air:

| Secret | Where it comes from |
| --- | --- |
| `TEAM_ID` | developer.apple.com → Account → Membership details → Team ID |
| `ASC_ISSUER_ID` | App Store Connect → Users and Access → Integrations → App Store Connect API (shown above the keys) |
| `ASC_KEY_ID` | the Key ID of an API key you create there with the **Admin** role |
| `ASC_KEY_P8` | the contents of that key's `.p8` file (open it in Notepad, copy everything) |

Before the first upload, create the app in App Store Connect → Apps → **+** → New App, with bundle ID
`com.whipsmartmacoy.buglizzer`.

## Project layout

```
Package.swift        SwiftPM package (depends on supabase-swift)
xtool.yml            xtool config: bundle ID
Sources/BugLizzer/
  BugLizzerApp.swift   app entry, sign-in routing, tabs, auto-refresh
  Store.swift          all Supabase reads/writes (mirrors the web app's DB object)
  Models.swift         table rows and write payloads
  Helpers.swift        config, dates (weeks start Monday), small shared views
  SignInViews.swift    email → code → name → waiting for approval
  PlanView.swift  ShopView.swift  RecipesView.swift  IngredientsView.swift  HouseholdView.swift
```

The app updates when you pull down on a list, when it comes back to the foreground, and every 30 seconds while it's open.
