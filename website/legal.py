"""The Terms and the Privacy Policy, written once.

    python website/legal.py && python website/build.py

The app shows these on its own Terms and Privacy screens, and the
website on terms.html and privacy.html. Razorpay and Google Play read
the website; travellers read the app. Two hand-kept copies drifted
(different dates, different contact lines), so both are generated from
the text below. Edit here, never in the outputs.
"""

import html
import io
import os
import re

ROOT = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(ROOT)

UPDATED = "December 2026"

TERMS = [
    ("About these terms",
     "These terms are the agreement between you and Batasari for using the "
     "Batasari app and website. By creating an account or using Batasari, you "
     "agree to them. If you don't agree, please don't use Batasari."),

    ("Who can use Batasari",
     "You must be 18 or older. Give your real name and date of birth, keep "
     "your login to yourself, and don't pretend to be anyone else. You are "
     "responsible for what happens on your account."),

    ("What Batasari is - and isn't",
     "Batasari helps travellers find each other, plan trips, chat in squads, "
     "split costs and stay safe. We don't organise trips or act as a travel "
     "agent: the private packages in the app are run by independent tour "
     "operators (see Private packages), and the local guides you can book "
     "work for themselves or for a trek company (see Local guides). Who you "
     "meet or travel with is your "
     "own decision. We can't check everyone: the Verified tick means two live "
     "photos from the app's face check were checked - automatically or by a "
     "person on our team - not that a person is safe or honest."),

    ("Bookings on other sites",
     "Book buttons open other websites and apps, such as IRCTC and bus, "
     "flight and hotel sites. Your booking, payment, cancellation and refund "
     "are with them, under their terms. Batasari may earn a commission from "
     "some partners, at no extra cost to you. Fares shown in Batasari can "
     "change - the booking site shows the final price."),

    ("Private packages",
     "Private packages are whole trips - travel, stay and sightseeing - sold "
     "by independent tour operators our team has checked and approved. The "
     "operator runs the trip and is responsible for it; Batasari is where you "
     "find and pay for it. You pay the full price shown, in the app, through "
     "Razorpay: Batasari keeps a commission from it, so nothing is added to "
     "the price you see, and the operator is paid their share 2 days after "
     "the trip ends. The operator's phone "
     "number and email appear once your payment is confirmed, and the "
     "operator receives your name, phone number and email for that booking, "
     "to plan the trip with you. Read the package's cancellation policy "
     "before you pay - cancellations and refunds follow it, and refunds go "
     "back to the way you paid. If something goes wrong - the operator "
     "doesn't answer, the trip doesn't run, it is very different from what "
     "was promised, or something unsafe happens - report it from Profile, "
     "Package Bookings, Report a problem (or Help & Support), up to 30 days "
     "after the trip ends. The operator's share then stays on hold while our "
     "team hears you and the operator, and decides whether the operator is "
     "paid or you get all or part of your money back. Both of you are told "
     "the decision and why. Premium members pay 2% less on private packages - it "
     "comes out of Batasari's commission, never the operator's share - and "
     "see a new package a day before everyone else."),

    ("Local guides",
     "Local guides are guides our team has checked and approved, with their "
     "documents, who work for themselves or for a trek company. The guide "
     "runs the outing and is responsible for it; Batasari is where you find "
     "and pay for them. You can book a guide for half a day (morning or "
     "afternoon) or for 1, 2 or 3 days in a row, from tomorrow up to six "
     "months ahead. Half a day costs the guide's half-day price and each "
     "full day their full-day price, for your whole group, up to the group "
     "size the guide shows. You pay "
     "in the app, through Razorpay: Batasari keeps a commission from it, so "
     "nothing is added to the price you see, and the guide is paid their "
     "share the day after your last day. A 3-day booking costs up to ₹50 "
     "less, or up to ₹100 less for Premium members, and Premium members pay "
     "2% less on every guide booking; the app shows the exact amount before "
     "you pay, and both come out of Batasari's commission, never the guide's "
     "share. You can add a tip of up to ₹5,000 when you book: all of it goes "
     "to the guide with their share, and Batasari keeps none of it. The "
     "guide's full name and phone number appear once your payment is "
     "confirmed, and the guide (and their trek company, if they work for "
     "one) receives your name, phone number and email for that booking. You "
     "can cancel for a full refund, tip included, up to 24 hours before the "
     "start (8 AM for a morning or a full day, 2 PM for an afternoon); after "
     "that there's no refund. If the guide cancels, you get everything back. "
     "If the guide doesn't come, tell us from Profile, Help & Support straight "
     "away, before the guide is paid."),

    ("Payments between travellers",
     "Batasari doesn't hold or move money between travellers. Split costs and "
     "Pay by UPI only open your own UPI app with the other person's UPI ID, "
     "so the payment is between you and them. Only pay people you trust, and "
     "only what you agreed. Batasari isn't responsible for money paid to "
     "another user and can't recover it, including money lost to fraud or a "
     "scam. Report scams to us, and to the National Cyber Crime Helpline: "
     "call 1930 or visit cybercrime.gov.in."),

    ("Batasari Premium",
     "Premium is optional. It costs ₹29 for 1 month or ₹78 for 3 months "
     "(₹87 less 10%). While the founding price lasts, early members pay ₹9 "
     "for 1 month or ₹24 for 3 months (₹27 less 10%). The price is shown "
     "before you pay and is charged once through Razorpay - it never renews "
     "automatically. Premium starts when the payment is confirmed and lasts "
     "until the same date one or three months later, plus 2 days to renew "
     "before the account returns to the free plan."),

    ("Free Premium",
     "Sometimes Batasari gives Premium free. When your face check is "
     "approved, you get 1 month (30 days) of Premium, once per person, for "
     "face checks approved from 9 December 2026. We also give codes: a "
     "code we send by Instagram "
     "message to someone new who follows @batasariapp and sends us their "
     "Batasari ID - it works only on that account - or a friend's Batasari "
     "ID used as a code. Codes work only on an account made in the last 30 "
     "days, each person gets each gift once, and a code we send works once, "
     "within 14 days. A friend's ID gives 14 days, and the friend who shared "
     "it gets 15 days, once, when a new friend's face check is approved. Free days are "
     "added to any Premium you already have. Codes have no cash value and "
     "can't be sold. We can refuse or take back free Premium given to fake "
     "accounts or got by tricks, suspended accounts don't get it, and we "
     "can end these offers at any time - "
     "codes already sent still work until their date. The Instagram offer "
     "isn't run or sponsored by Instagram. Full rules: "
     "batasariapp.com/free-premium.html"),

    ("Refunds",
     "If you buy Premium and haven't used any Premium benefit, you can ask "
     "for a full refund within 24 hours of paying. After that, or once a "
     "benefit has been used, that period's fee isn't refundable. For a "
     "private package, the operator's cancellation policy, shown before you "
     "pay, decides what is refunded; if you report a problem with the trip, "
     "our team may refund all or part of it after hearing you and the "
     "operator. For a local guide, you get everything back, tip included, if "
     "you cancel up to 24 hours before the start or if the guide cancels. "
     "Full policy: batasariapp.com/refund.html"),

    ("Your posts and messages",
     "You own what you post - trips, photos, posts, comments and messages. You let "
     "Batasari store it and show it to the people it's meant for, only to "
     "run the app. Don't post anything illegal, hateful, sexual, violent or "
     "misleading, or anyone's photo or personal details without their "
     "permission. We can remove content that breaks these rules. You can "
     "report or block anyone from the ⋮ menu. Chats are monitored for "
     "safety: if someone in a chat reports another member, our safety team "
     "can read that chat to look into it."),

    ("Places you share",
     "A secret place you share is public: its name, your photo and words, "
     "where it is, and your first name. Share only places anyone may visit - "
     "never someone's home or private land - with a photo you took, mark any "
     "risks such as deep water or steep edges, and leave out phone numbers "
     "and links. A place several people report is hidden until our team "
     "looks, and we can remove any place. Visiting one is at your own risk: "
     "check the conditions, go with others and respect local rules."),

    ("Not allowed",
     "Fraud and scams, including asking for money up front for a trip that "
     "isn't real; harassment, threats or hate; fake profiles or pretending "
     "to be someone else; spam or advertising; anything illegal; and "
     "misusing the app, such as trying to break into it or collecting other "
     "users' data."),

    ("Suspending and deleting accounts",
     "We can suspend or close accounts that break these terms or the law, or "
     "to keep others safe. You can delete your account at any time from "
     "Profile → Privacy & Security, or at batasariapp.com/delete-account.html."),

    ("Safety",
     "Meet in a public place first, tell someone your plans, and use the "
     "Safety tools in the app. In an emergency, call 112. Our safety "
     "features help, but we can't guarantee what other people do."),

    ("Limits of our responsibility",
     "Batasari is provided as it is. As far as the law allows, we aren't "
     "responsible for losses from trips, meetings, payments between users, "
     "bookings on other sites, or the app being unavailable. Nothing here "
     "takes away your rights under Indian consumer law."),

    ("Changes to these terms",
     "We may update these terms. If a change matters, we'll tell you in the "
     "app before it applies. Using Batasari after that means you accept the "
     "new terms."),

    ("Law",
     "These terms are governed by the laws of India."),

    ("Contact and complaints",
     "Questions or complaints: support@batasariapp.com, or Help & Support in "
     "the app. Grievance Officer (under the IT Rules, 2021): Lokesh Alla, "
     "Founder - support@batasariapp.com. We acknowledge complaints "
     "within 24 hours and resolve them within 15 days."),
]

PRIVACY = [
    ("Introduction",
     "This policy explains what Batasari collects about you, why, who can "
     "see it, and how to have it deleted. It applies to the Batasari app "
     "and website."),

    ("What we collect",
     "Your name, email address or phone number, and date of birth (to "
     "confirm you're 18 or older); your gender (female, male, or that you'd "
     "rather not say) and the languages you speak; your profile photo and "
     "anything else you "
     "add to your profile; the trips, posts, comments, photos and messages you share; "
     "the secret places you share; where you're going next, if you add it "
     "in Connect, and who you connect with; when you last had the app open "
     "(for Online now); your live location on a trip, if you share it "
     "(only the latest place); your rough location, if you turn on Nearby "
     "in Connect (rounded to about 1 km); your rider help requests and the messages "
     "in them, and your latest position while you're on a ride; your "
     "phone's push token (from Google's Firebase), so alerts reach your "
     "phone - deleted when you sign out; if you're a man in a chat with women "
     "travellers, when you tapped I understand on our note about respect; "
     "your UPI ID if you add one for Split costs; two photos from the app's face "
     "check (the front of your face and one side), if you ask to be verified; "
     "your Premium payments (handled by Razorpay - we never "
     "see your card or UPI PIN); the free Premium you're given (for getting "
     "verified or with a code); the free Premium codes you use, and whose "
     "Batasari ID you used as one (they see only how many friends joined, "
     "never who); your Instagram username, if you message us there for a "
     "code - kept with it while the offer runs and for 3 months after; and any feedback or "
     "support messages you send."),

    ("Location",
     "With your permission, Batasari uses your location to show places near "
     "you, and shares it with a squad only when you choose to share it in "
     "that squad's chat - once, or live until the trip ends. Your family "
     "link is separate: anyone you send it to sees your first name, the "
     "trip and where you are, until you stop it or the trip ends, and the "
     "link then stops working. While live location runs, your phone shows "
     "a notification, and we keep only your latest position - deleted when "
     "sharing stops. For Near you in Connect, the app works out on your "
     "phone only the name of the city you're in and sends just that name; "
     "it counts for 3 days, and Near you never shows anyone your exact "
     "location or how far away you are. Nearby in Connect is separate, and "
     "works only when you turn it on: your phone sends a rough location, "
     "rounded to about 1 km, and Verified travellers who also turned on "
     "Nearby within 10 km see only about how far away you are, such as "
     "3 km - never your location or a map. It's deleted 24 hours after you last "
     "open Nearby, or at once when you turn it off. Your emergency contacts stay on "
     "your phone and aren't sent to us; SOS and the family link use your "
     "phone's messages app, so you see every message before it goes. A "
     "secret place you share shows where that place is; others see it two "
     "hours after you share it, so nobody can tell you are there at that "
     "moment. On the day of a day plan, your phone checks whether you have "
     "reached each stop - with Batasari closed too, while a notification "
     "shows, until you stop it; only that you reached it, and when, is "
     "saved and shown to the people on that plan - never your position. On "
     "the days of a trip you're on, while Batasari is open, your phone "
     "checks whether you have reached its destination; only that you "
     "reached it, and when, is saved, to count the trip in your Trips "
     "completed - never your position. Rider help: if you choose to help "
     "other riders, then while you're on a ride your phone sends where you "
     "are every few minutes - with Batasari closed too, while a "
     "notification shows - until you stop the ride or 12 hours pass. We "
     "keep only your latest position, and use it only to work out who is "
     "within 10 km of a rider who asks for help; nobody sees it, and it's "
     "deleted when the ride stops. When you ask riders for help, your spot "
     "is kept up to date while you wait. Riders who are alerted see what's "
     "wrong, about how far away you are and in which direction - only the "
     "rider who says they'll come sees your spot, your first name and "
     "photo, until it's sorted. A request's spot is deleted a day after it "
     "ends, and the request itself after 30 days."),

    ("How we use it",
     "To run Batasari: to show your profile and trips to other travellers, "
     "connect you with people going your way, keep the community safe, "
     "answer support requests, and improve the app. Only your age is shown "
     "to others, never your date of birth; Premium members can look for "
     "travellers by an age range and a language they speak. Signed-in travellers can find "
     "you by name or by the Batasari ID on your profile, and see only your "
     "name, photo, home city and whether you are verified. Once you are "
     "verified, Connect also shows you to travellers going your way: your "
     "name, photo, age, gender, home city, where you're going next and "
     "where you're starting from if you add them, and whether you're "
     "online now. Near you shows verified travellers in the same city: "
     "your home city, or the city you're in now if you allow location "
     "(others see that city only when it's their city too). Turn off "
     "“Let others find me” in "
     "Privacy & Security and you're not shown in Connect or found by name "
     "(your Batasari ID still finds you). The face check finds your face, "
     "a blink and a turn of your head on your own device; only the two "
     "photos you upload are sent. They may be checked automatically by an "
     "AI service (Claude, by Anthropic), which gets only those two photos "
     "and the gender you chose - not your name or anything else - and "
     "doesn't use them to train its AI; otherwise, or if the automatic "
     "check can't decide, a person on our verification team looks. Every "
     "look by our team is recorded, and women's photos are checked by women "
     "on the team whenever one is available. We don't keep the photos: "
     "they're deleted automatically as soon as the check is decided, "
     "approved or not. If the face check sees "
     "a photo or a screen instead of a live face three times in a day, it "
     "waits 24 hours and lets our safety team know. Your gender "
     "is shown on your profile and on your cards in Connect and on trips "
     "(Female, Male or Prefer not to say), so travellers know who they "
     "are meeting; it can't be changed once saved, except by our team if "
     "it's wrong. It is also used for women-only and men-only trips - "
     "which only verified women, or men, can see and join - and, if you "
     "choose it in Connect, to show you only to your own group (women, or "
     "people who preferred not to say): then only they see you there, can "
     "ask to connect with you or see when you're online. Chats are private to the people in them; if someone "
     "in a chat reports another member, our safety team can read that chat "
     "for 90 days to look into the report, and every such review is "
     "recorded. Messages sent through the contact form on our website may be "
     "read and answered by the same AI service; anything about money, safety, "
     "a complaint or deleting an account is passed to a person."),

    ("If you join as a partner",
     "If you apply to work with Batasari as a partner - a bus operator, tour "
     "company, hotel, activity company or guide - we collect your business "
     "and contact details and the documents you upload, such as the owner's "
     "Aadhaar and PAN, your GST certificate, licences, insurance, bank proof "
     "and, for guides, your certificates. They're stored privately: only you "
     "and our partner team can open them. Before a person on our team checks "
     "them, an AI service (Claude, by Anthropic) looks at each document and "
     "notes whether it seems to be the right one, readable and in date; it "
     "doesn't use them to train its AI, and our team always makes the "
     "decision. Your bank details are used only to pay you."),

    ("Who we share it with",
     "Batasari does not sell your personal information. It is shared only "
     "with services that run the app for us (such as hosting, email, "
     "payments, push notifications, and the AI checks of face-check photos, "
     "partner documents and website messages), when the law "
     "requires it, or when you choose to share it. "
     "When you book a private package, the tour operator receives your name, "
     "phone number and email, how many are travelling and your start date, to "
     "run the trip; you receive the operator's phone number and email. "
     "When you book a local guide, the guide (and their trek company, if "
     "they work for one) receives your name, phone number and email for "
     "that booking; you receive the guide's full name and phone number."),

    ("Keeping it safe",
     "We use industry-standard security to protect your information. No "
     "online service can promise complete security."),

    ("Batasari is for adults",
     "Batasari is only for people 18 and older. We don't knowingly collect "
     "information from anyone younger; if we learn that we have, we delete "
     "it."),

    ("Your rights",
     "You can see and update your profile, change your privacy settings, "
     "and delete your account at any time - in the app under Profile → "
     "Privacy & Security, or at batasariapp.com/delete-account.html. "
     "Deleting your account deletes your profile, posts, comments, photos and "
     "feedback."),

    ("Changes to this policy",
     "We may update this policy. Important changes will be shown in the app "
     "first."),

    ("Contact and complaints",
     "Questions about your data: support@batasariapp.com, or Help & Support "
     "in the app. Grievance Officer (under the IT Rules, 2021): Lokesh Alla, "
     "Founder - support@batasariapp.com. We acknowledge complaints "
     "within 24 hours and resolve them within 15 days."),
]

# What "I agree to the Batasari Community Guidelines" means - the rules
# the Terms already set, said plainly.
GUIDELINES = [
    ("Respect every traveller, and women most of all",
     "Be kind and humble with everyone you meet on Batasari, and take extra "
     "care with women. No harassment, threats, hate, sexual messages or "
     "anything that makes someone uncomfortable - and when someone says "
     "no, or doesn't answer, leave it there. Never message, follow or "
     "pressure a woman who hasn't accepted your connect request; no "
     "comments on her looks, no unwanted photos, and no asking for her "
     "number or address. Women-only trips, and women who chose Women in "
     "Connect, are for women only. Harassing a woman brings severe action: "
     "the account is suspended or closed, and we report it to the police "
     "where the law requires."),

    ("Be real",
     "Use your real name and a photo of you, and keep to one account. Fake "
     "profiles, or pretending to be someone else, get accounts closed."),

    ("No scams",
     "Never ask anyone to pay up front for a trip, a seat or a room, and "
     "never pay a stranger in advance. Pay only your share of what you've "
     "actually spent together, through Split costs. Batasari never asks for "
     "your OTP or UPI PIN - don't share them with anyone."),

    ("Stay safe",
     "Meet in a public place first, tell someone at home your plans, and "
     "use the Safety tools in the app. In an emergency, call 112."),

    ("Post what's yours, and what's okay",
     "No illegal, hateful, sexual, violent or misleading posts or comments, no spam or "
     "advertising, and no one else's photo or personal details without "
     "their permission."),

    ("Report and block",
     "If something feels wrong, report it or block the person from the ⋮ "
     "menu. Our safety team looks at every report, and can remove content "
     "and suspend accounts that break these guidelines or our Terms."),
]

LINKS = [
    ("batasariapp.com/refund.html", '<a href="/refund.html">batasariapp.com/refund.html</a>'),
    ("batasariapp.com/free-premium.html", '<a href="/free-premium.html">batasariapp.com/free-premium.html</a>'),
    ("batasariapp.com/delete-account.html", '<a href="/delete-account.html">batasariapp.com/delete-account.html</a>'),
    ("support@batasariapp.com", '<a href="mailto:support@batasariapp.com">support@batasariapp.com</a>'),
    ("cybercrime.gov.in", '<a href="https://cybercrime.gov.in" rel="noopener">cybercrime.gov.in</a>'),
]


def to_html(text):
    out = html.escape(text, quote=False)
    for plain, linked in LINKS:
        out = out.replace(plain, linked)
    return out


def page(meta_title, description, path, heading, sections):
    cards = "\n\n".join(
        f"""  <div class="legal-card">
    <h2>{html.escape(t, quote=False)}</h2>
    <p>{to_html(body)}</p>
  </div>"""
        for t, body in sections
    )
    return f"""<!--META {{
  "title": "{meta_title}",
  "description": "{description}",
  "path": "{path}",
  "nav": "legal"
}} -->

<!-- Generated by website/legal.py - edit the text there, not here. -->

<section class="page-hero">
  <div class="container">
    <span class="eyebrow">Legal</span>
    <h1>{heading}</h1>
    <p class="updated" style="color:var(--muted);margin-top:10px">Last updated: {UPDATED}</p>
  </div>
</section>

<section class="section-sm">
  <div class="container prose">
{cards}
  </div>
</section>
"""


def dart_string(text):
    assert "$" not in text and '"' not in text, text
    return '"' + text.replace("\\", "\\\\") + '"'


def screen(class_name, title, sections):
    calls = "\n\n".join(
        f"""            buildSection(
              {dart_string(t)},
              {dart_string(body)},
            ),"""
        for t, body in sections
    )
    return f"""import 'package:flutter/material.dart';

import '../../theme/look.dart';
import '../../widgets/look_page.dart';
import '../../widgets/look_widgets.dart';

// Generated by website/legal.py, which also writes the website's copy -
// edit the text there, not here, so the two can't drift apart.
class {class_name} extends StatelessWidget {{
  const {class_name}({{super.key}});

  Widget buildSection(String title, String content) =>
      _Section(title: title, content: content);

  @override
  Widget build(BuildContext context) {{
    return Scaffold(
      appBar: const LookBar(),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const LookPageTitle(
              {dart_string(title)},
              hint: "Last updated {UPDATED}",
              padding: EdgeInsets.zero,
            ),

            const SizedBox(height: 8),

{calls}
          ],
        ),
      ),
    );
  }}
}}

class _Section extends StatelessWidget {{
  const _Section({{required this.title, required this.content}});

  final String title;
  final String content;

  @override
  Widget build(BuildContext context) {{
    final l = context.look;

    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Container(
        padding: const EdgeInsets.only(top: 14),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: l.rule)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(title, style: LookText.heading(21, color: l.ink)),
            ),
            const SizedBox(height: 8),
            Text(
              content,
              style: TextStyle(fontSize: 15, height: 1.55, color: l.ink),
            ),
          ],
        ),
      ),
    );
  }}
}}
"""


def write(path, text):
    with io.open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


write(os.path.join(ROOT, "pages", "terms.html"), page(
    "Terms of Service – Batasari",
    "The terms for using Batasari: who can use it, Premium, payments between travellers, bookings on other sites and your content.",
    "/terms.html", "Terms of Service", TERMS))

write(os.path.join(ROOT, "pages", "privacy.html"), page(
    "Privacy Policy – Batasari",
    "What Batasari collects, why, who can see it, and how to have your data deleted.",
    "/privacy.html", "Privacy Policy", PRIVACY))

write(os.path.join(ROOT, "pages", "guidelines.html"), page(
    "Community Guidelines – Batasari",
    "How to travel together on Batasari: be real, be respectful, no scams, stay safe.",
    "/guidelines.html", "Community Guidelines", GUIDELINES))

write(os.path.join(REPO, "lib", "screens", "profile", "community_guidelines_screen.dart"),
      screen("CommunityGuidelinesScreen", "Community Guidelines", GUIDELINES))

write(os.path.join(REPO, "lib", "screens", "profile", "terms_conditions_screen.dart"),
      screen("TermsConditionsScreen", "Terms & Conditions", TERMS))

write(os.path.join(REPO, "lib", "screens", "profile", "privacy_policy_screen.dart"),
      screen("PrivacyPolicyScreen", "Privacy Policy", PRIVACY))

print("legal pages written")
