# App Store listing: everything to paste into App Store Connect

Fields are within Apple's limits (counted). Anything in `[BRACKETS]` is something only you can fill in.
The public pages assume GitHub Pages is switched on for this repository (see "Website" below).

## App information

| Field | Value |
|---|---|
| Name (12/30) | Support Slot |
| Subtitle (18/30) | Find your next gig |
| Primary category | Music |
| Secondary category | Entertainment |
| Bundle ID | `com.supportslot.app` |
| Version | 1.0 |
| Copyright | © 2026 [YOUR NAME OR COMPANY] |
| Privacy Policy URL | https://sean2swaggy.github.io/SupportSlot/privacy.html |
| Support URL | https://sean2swaggy.github.io/SupportSlot/support.html |
| Marketing URL (optional) | https://sean2swaggy.github.io/SupportSlot/ |

## Version information

(Posting listings is free for every promoter; the Team plan only adds tools and teams.)

**Promotional text (123/170)**

Browse real gigs near you, apply in a few taps and get booked. Free for UK artists: no pay-to-play, and nobody takes a cut.

**Keywords (99/100)**

gigs,music,live music,bands,musician,promoter,venue,booking,open mic,gig finder,artists,showcase,UK

(The words in the app's name are already searched, so they are left out.)

**Description (1678/4000)**

```
Support Slot helps independent UK artists find gigs, and helps venues and promoters find the right acts.

FOR ARTISTS
• Browse real gigs near you, each with a clear reason it suits your genre, location and size
• Apply in a few taps with a track and a short note
• Get an offer from the promoter, accept it in the app, and add the gig to your calendar with reminders
• Message promoters, keep your bookings in one place, and build your reputation with reviews
• Free. Artists never pay to apply, be booked or be seen. No pay-to-play, ever.

FOR PROMOTERS AND VENUES
• Post a gig and see who applies
• Shortlist applicants, send an offer with the date, times and agreed terms, and confirm when the artist accepts
• Message artists, reschedule or cancel, and get notified of everything that matters
• Free to use: post as many gigs as you like

TEAM PLAN (optional, for promoters)
Unlock a private artist roster, availability requests and templates, show schedules, a bookings export, and the ability to invite people to help you book.
• Team Monthly: £19.99 a month
• Team Yearly: £49.99 a year
Payment is charged to your Apple ID when you confirm the purchase. Subscriptions renew automatically unless you cancel at least 24 hours before the end of the current period. Manage or cancel any time in Settings > your name > Subscriptions.

NO MONEY THROUGH THE APP
Support Slot never takes, holds or processes payment between artists and promoters. Once an artist accepts an offer, the promoter pays them directly, and nobody takes a cut.

Terms of Service: https://sean2swaggy.github.io/SupportSlot/terms.html
Privacy Policy: https://sean2swaggy.github.io/SupportSlot/privacy.html
```

**What's new (version 1.0):** First release.

## In-app purchases (create exactly these two, in one subscription group)

| Reference name | Product ID | Price | Type |
|---|---|---|---|
| Team Monthly | `com.supportslot.app.team.monthly` | £19.99 | Auto-renewing subscription |
| Team Yearly | `com.supportslot.app.team.yearly` | £49.99 | Auto-renewing subscription |

- Subscription group name: **Team plan**. Display name for both: "Team plan". Description: "Private promoter tools and building a team."
- **Do not create a Gig diary product.** The feature was removed.
- Each purchase needs a **review screenshot of the paywall** with the price showing. Take it from a TestFlight build once the products exist (I can prepare it).
- The paywall already shows the renewal wording, Terms and Privacy links, and "Restore purchases", which Apple requires.

## Age rating

Answer the questionnaire honestly: the app has user-to-user messaging and user-generated content, which raises the rating. Your terms say users must be **16 or over**, so choose the 16+ rating (or the closest option that matches) if Apple offers a choice.

## App Privacy ("nutrition label")

Declare these as **collected, linked to the user, not used for tracking**:

| Data type | What it is | Why |
|---|---|---|
| Contact info: email address | Sign-in and sign-up codes | App functionality |
| Contact info: name | Artist or company name | App functionality |
| User content: photos | Profile photo, poster images | App functionality |
| User content: other | Bio, track links, messages, listings, reviews | App functionality |
| Location: coarse location | Optional home town, kept as a point rounded to about 1 km | App functionality |
| Identifiers: user ID | Account ID | App functionality |
| Purchases | Team plan status | App functionality |

Not collected: analytics, advertising data, crash reports, contacts, health, financial info, browsing history. **Tracking: No.**
Our hosting provider keeps ordinary request logs (such as IP addresses). Decide with your legal adviser whether Apple wants that declared; the privacy policy mentions it.

## Review notes (paste into "App Review Information")

```
Support Slot connects UK artists with venues and promoters for gigs. No money passes through the app; the only purchase is an optional promoter subscription (Team plan) through Apple.

Sign-up needs an 8-digit code emailed to the person, so please use the demo accounts below.

Artist demo account:   [EMAIL]   password: [PASSWORD]
Promoter demo account: [EMAIL]   password: [PASSWORD]

Things to try:
- Artist: browse gigs, open one, tap Apply, send an application. Me tab > Help & support, and Me tab > Settings (download data, delete account).
- Promoter: My gigs > open a listing > review the applicant > Make offer. The Team plan paywall is under Tools.
- Reporting: tap Report on a listing, conversation or profile. Artists can block a promoter from a conversation.

Contact for review questions: [YOUR EMAIL] / [YOUR PHONE]
```

Apple needs the demo accounts to contain **content to look at** (a few gigs and an application). Decide with the owner how to provide that honestly (clearly labelled sample gigs, or real ones). Delete the demo accounts' data afterwards if they were fake.

## Other App Store Connect answers

- **Export compliance:** the app only uses standard HTTPS, and `ITSAppUsesNonExemptEncryption` is already set to false in the app, so no prompt.
- **Content rights:** you own or have the rights to the content (artists upload their own).
- **Advertising identifier:** No.
- **Account deletion:** in the app (Me tab > Settings > Delete my account). Apple requires this for apps with accounts.
- **User-generated content safeguards:** reporting, blocking, a published Terms and Trust & Safety policy, and a staff team who act on reports. All present.

## Screenshots

Apple needs screenshots for the largest iPhone size (6.9-inch) and accepts it for smaller ones. The simulator needs real-looking content first (see the review notes above), so screenshots come after the demo content decision. Suggested six: Discover, a gig with "how it fits", Apply, an offer, "You're booked" with Add to calendar, and Messages.

## Website (privacy, terms, support pages)

The pages are generated from the app's own legal text so they always match it.
1. Fill in `site/site.config.json` (your name or company, a postal address you are happy to publish, and a support email). Publishing is refused until you do.
2. Run `bash scripts/publish-site.sh`. It pushes the built pages to a `gh-pages` branch.
3. On GitHub: Settings > Pages > Source "Deploy from a branch", branch `gh-pages`, folder `/ (root)`.
4. Check the three URLs in the table above open. Then paste them into App Store Connect.
