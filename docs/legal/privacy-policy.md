# Sill Privacy Policy

**Effective date:** {{EFFECTIVE_DATE}}  
**Last updated:** {{EFFECTIVE_DATE}}

Sill ("Sill," "we," "us," or "our") is operated by Zachary Yao, an individual based in the Philippines. This policy explains what information the Sill website (the "Website") and the Sill iPhone app (the "App") handle, why, who receives it, and what you can do about it.

Where the EU or UK General Data Protection Regulation applies, Zachary Yao is the data controller for the personal data described here.

Questions or requests: **vicztan@gmail.com**

**In short:** the Website stores your email address if you join the waitlist, and nothing else you type. The App has no sign-up. Your widgets and chats are saved on your iPhone. When you use AI in a test build, your request and the design you are changing go to a computer we operate and to an AI provider. What widgets read from Health, Calendar, Photos and other iPhone apps stays on your iPhone, apart from the coordinates Apple uses to name a place. If you connect another service, such as Notion, our server stores what it needs to read that service for you. App analytics are optional and off by default. We do not sell your information, show ads, or use tracking cookies.

---

## 1. The Website and waitlist

**Waitlist.** If you join the waitlist, we store your email address and the time you signed up. We use them to send your invite and occasional updates about Sill. Joining is optional. To leave the list, email vicztan@gmail.com or reply to any message we send, and we will delete your address.

**Technical data.** When you open the Website, our hosting provider, Vercel, receives your IP address and standard request information such as the page requested and your browser type. When you submit the waitlist form, the request passes through Vercel to our database provider, Supabase. We do not store your IP address with your waitlist entry.

**Cookies.** The Website does not set cookies and does not use analytics, advertising or tracking tools. Its fonts and images are served from the Website itself.

---

## 2. The App

The App is being tested and is not publicly available yet. This section describes how it works today. We will update it before a public release if anything changes.

**No sign-up.** The App does not ask for your name, email address or a password.

**Your widgets and chats.** The widgets you make, their earlier versions and your chat text are saved on your iPhone. When you ask the AI to make or change a widget, the information described under "AI generation" below leaves your iPhone.

**Information from your iPhone.** A widget can show information from Apple Health, Calendar, Reminders, Contacts (birthdays), Photos, Apple Music, Apple Home, motion, location, Focus status and battery. The App reads these only when a widget uses them, and iOS asks for your permission where it requires it. The App saves what the widget needs on your iPhone. We do not send this information to our server. You can turn off access at any time in iPhone Settings.

**Place names.** To show the name of a place for your location or for a photo, the App asks Apple's geocoding service, so Apple receives those coordinates.

**Pictures from the web.** When a widget uses a picture that Sill found for it, your iPhone downloads that picture once from the site that hosts it, such as a public web page, Wikimedia or NASA, and keeps a copy. That site receives your IP address. The words used to search for the picture go to a web search, Wikimedia, NASA and Openverse from our server, without anything that identifies you.

**Weather.** If a widget shows weather, the App sends the place you typed, and that place's coordinates, to Open-Meteo, a weather service. Open-Meteo also receives your IP address. The App does not send Open-Meteo your iPhone's location unless you ask for weather that follows you. For such a widget, it sends your location rounded to about one kilometer. You can stop this by choosing a place for the widget, removing location from it, or turning off location access in iPhone Settings.

**Web data.** A widget can load information from a web address in its design. Your iPhone contacts that address directly, so the site that runs it receives your IP address and standard request information.

**AI generation.** AI generation is currently limited to test builds. In those builds, your request, the design you are changing and preview pictures of the draft go to a computer we operate, which passes them to an AI model provider. If you attach a picture, its main colors and shape go along, but the picture itself stays on your iPhone. A design can include text you added, a weather place and its coordinates, internal identifiers for a chosen calendar or contact, and the private web address of its connected data. If you connected a service, the AI can also read information from it to build your widget.

The model chosen in the test build decides which provider receives this. Providers can include Anthropic, OpenAI, Meta, DeepSeek, Z.ai (GLM) and Moonshot AI (Kimi), and some requests pass through OpenCode. They handle information under their own terms. Please do not put sensitive information in a request. Before we open AI generation to the public, we will update this section.

**Connected apps.** You can choose to connect a service such as Notion, Todoist or Linear. When you open Connected apps, the App creates a random identifier for your iPhone on our server, even if you do not connect anything. It is not linked to your name or email address. If you connect a service:

- You sign in on the service's own page. We never see your password. The service gives us access tokens, which we encrypt before we store them.
- Our server stores which service you connected, which information each widget reads, and the latest copy of that information, so the widget can show it.
- Our server refreshes that information on a schedule while the widget's data source exists, even when the App is closed.
- Each widget loads its latest copy through a long, random web address. Anyone who has that address could read that copy, so do not share it.
- Sill is designed only to read from your connected services. We use only tools that the service marks as read-only or whose names indicate reading, and we rely on the service to label them correctly. Some services offer only a permission that also allows changes. The service's sign-in page shows what you are granting.

**Health information from a connected service.** Some services, such as athletedata, hold health information. If you connect one, our server stores the health information your widget shows, and the AI provider receives it when you make the widget. We do this only with your explicit consent, which the App asks for before you connect. You can withdraw it by disconnecting the service.

**Test builds that use our computer.** Some test builds connect to a computer we operate instead of our server. On that computer, access tokens are stored in a file that is not separately encrypted, and testers who use the same computer share its connections. "Delete server data" does not reach it. To delete data there, disconnect each service in the App and email us to remove saved AI requests.

**TestFlight.** If you test the App through Apple's TestFlight, Apple gives us information such as your name and email address (unless you joined by public link), device model, iOS version, how often you used the test build, crash logs, and any feedback or screenshots you send. We use it to run the test and fix problems.

**Technical data.** When the App contacts our server, Supabase receives your IP address and standard request information.

**Optional usage analytics.** If you turn on Share usage analytics, Sill sends PostHog in the US a random ID, app and device information, and which screens you visit and actions you take, including widget saves, connection attempts and purchases. We also record widget size, whether you are editing, approximate build times and the plan you try to purchase. We use these to understand which features work and where people run into problems. These events exclude your prompts, widget contents and account ID. We keep a private link between your device account and the random ID on our server so we can request deletion. You can turn sharing on or off in Settings > Privacy. Delete server data also requests deletion of your analytics history.

The App does not use advertising identifiers or track you across other companies' apps and websites.

---

## 3. How we use information

- Send waitlist invites and updates about Sill
- Make, show and refresh the widgets you ask for
- Understand usage and diagnose failures if you choose to share analytics
- Answer your questions and requests
- Keep the Website and server secure and working
- Meet our legal obligations

We do not sell or rent personal information, and we do not use it for advertising. We do not use your widgets, chats or connected information to train AI models. AI model providers handle what they receive under their own terms, which may differ. We do not make decisions about you based only on automated processing that have legal or similarly significant effects.

---

## 4. Who receives information

| Recipient | Why | What it receives |
|---|---|---|
| **Supabase** | Database and server functions | Waitlist email and sign-up time, connected-app data described in Section 2, optional analytics ID mapping, IP address and request information |
| **PostHog (US)** | Optional product analytics | Random analytics ID, feature use, failure events, purchase interactions and app and device information |
| **Vercel** | Website hosting | IP address and request information; your waitlist email as it passes through to Supabase |
| **Google (Gmail)** | Our email inbox | Messages you send us, our replies, and your email address when we send a waitlist message |
| **Apple** | iOS services, TestFlight and place names | Coordinates for place names, your email address if we invite you to TestFlight by email, and information Apple handles under its own privacy policy |
| **Open-Meteo** | Weather and place search | The place you typed, its coordinates, your approximate location if you ask for weather that follows you, IP address |
| **AI model providers** | Making and changing widgets in test builds | The information described under "AI generation" |
| **Services you connect** | Reading the information you chose | Requests made with the access you granted |

If we start using an email delivery service to send waitlist messages, we will add it to this table before we use it.

Apple, Open-Meteo and the services you connect handle information under their own privacy policies.

We may also disclose information if the law requires it, or where needed to protect the rights or safety of our users, the public or Sill. If Sill is transferred to a new operator, personal information may move with it, and the new operator must honor this policy.

---

## 5. How long we keep information

**Optional analytics.** Turning off sharing stops new collection. It does not erase earlier events. We keep the private ID mapping until you delete server data, which also requests erasure of the associated events from PostHog.

- **Waitlist email:** until you ask us to remove it, or until we no longer need the list to send invites and updates about Sill.
- **Connected apps:** when you disconnect a service, we delete its access tokens and the widget data stored on our server. Information already shown in a widget can remain on your iPhone until you delete that widget. If you do not disconnect, we keep this data until you delete your server data.
- **AI requests in test builds:** the computer we operate saves each finished request, the resulting design and technical details such as the model used. It does not save the preview pictures. We keep these records while we are testing AI generation, and delete yours sooner if you email us.
- **Widgets and chats on your iPhone:** until you delete the widget or the App. Copies may also be in your own iPhone backups.
- **Support messages:** as long as we need them to answer you and keep a record of your request.
- **Server logs:** Supabase lists one day of log access for the plan we use. Vercel and Supabase may keep their own records for longer under their policies.

**Deleting your server data.** If Sill has created a device account, open Settings > Privacy and choose "Delete server data." This deletes your random identifier, your connections, their access tokens and the stored widget data from our database. It does not delete widgets on your iPhone or anything in the services you connected. We keep a record that the deletion happened, containing the old random identifier, for about 30 days. If the App says it could not confirm the deletion, try again or email us.

Deleting the App does not delete server data by itself. Use "Delete server data" first.

Disconnecting a service does not cancel the permission at the service itself. To do that, remove Sill in that service's own settings.

---

## 6. Your rights

Depending on where you live, you may have the right to access, correct, delete or receive a copy of your personal information, to object to or limit how we use it, and to withdraw consent. Withdrawing consent does not affect what we did before you withdrew it.

Email **vicztan@gmail.com** to make a request. It is free unless the law allows a fee. We may ask for information to confirm the request is yours. Because the App has no sign-up, we may not be able to tell which server data belongs to you from your email address alone. "Delete server data" in the App is the most direct way to remove it. We will reply within the time the law requires.

**Philippines.** The Data Privacy Act of 2012 (Republic Act No. 10173) gives you the right to be informed, to access and correct your information, to object, to have information blocked, removed or destroyed in the cases the law describes, to data portability, to claim damages, and to complain to the National Privacy Commission at [privacy.gov.ph](https://privacy.gov.ph). For privacy matters, contact Zachary Yao at vicztan@gmail.com.

**EU and UK.** Where the GDPR or UK GDPR applies, our legal bases are:

- Waitlist messages: your consent, which you can withdraw at any time.
- Making widgets, connected apps, weather and other features you ask for: performing our agreement with you.
- Health information from a connected service: your explicit consent.
- Security, server logs, test feedback and answering messages: our legitimate interest in running Sill safely and helping you.
- Handling privacy requests and required records: our legal obligations.

You can complain to your local data protection authority or, in the UK, to the Information Commissioner's Office. You can also complain to us directly by email.

**California.** We do not sell or share personal information as California law defines those terms.

---

## 7. Where information is processed

Sill is operated from the Philippines. Our Supabase database is hosted in Ireland. Vercel and the other recipients in Section 4 may process information in other countries, including the United States. Privacy laws differ between countries. Email us if you want to know about the safeguards that apply to a transfer.

---

## 8. Security

On our server, we encrypt the access tokens for connected apps before storing them, use encrypted connections, and do not allow the Website or App to read the connected-app or waitlist tables directly. Test builds that use our computer work differently, as Section 2 describes. No system is completely secure, and we cannot guarantee security.

If a breach affects your personal information, we will notify you and the authorities when and as the law requires.

---

## 9. Children

Sill is for people aged 13 and older. The Website and App do not ask for or verify your age. If you are under 18, or under the age at which you can consent where you live, ask a parent or guardian to read this policy and agree before you join the waitlist or use the App. We do not knowingly collect personal information from children under 13. If you believe a child under 13 has given us information, email vicztan@gmail.com and we will delete it.

---

## 10. Changes to this policy

We will update this page and its "Last updated" date when our practices change. If a change is significant, we will tell you before it takes effect, on the Website, in the App or by email. If the law requires your consent for a change, we will ask for it.

---

## 11. Contact

Zachary Yao, operator of Sill  
Philippines  
**vicztan@gmail.com**
