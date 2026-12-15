# Parent Interviews

Interview study with parents on SelfHelp 1. A parent scans a QR code, gives
consent and an email address, and books a time for an online interview. The
interviews run on a self-hosted, audio-only Jitsi and are transcribed on the
university's GPU cluster.

One SQL migration builds the SelfHelp part from stock components: two
SurveyJS surveys, three pages, the emails and the study CSS. It registers no
hooks and ships no PHP.

| Part | Where |
|---|---|
| Consent, booking, emails, researcher list | this repo, `server/db/v1.0.0.sql` |
| Booking question (`bookingslot`) | [sh-shp-survey_js](https://github.com/humdek-unibe-ch/sh-shp-survey_js) v1.9.0, `docs/BOOKING_SLOT.md` |
| Interview calls, audio-only recording | [jitsi-meet-audio-only](https://github.com/humdek-unibe-ch/jitsi-meet-audio-only) |
| Transcription | to follow in this repo |

## Requirements

- [SelfHelp](https://github.com/humdek-unibe-ch/sh-selfhelp) **v7.14.1+**:
  - emails to parents need the fix for guests in form actions; without it they are lost while `DEBUG` is on;
- [sh-shp-survey_js](https://github.com/humdek-unibe-ch/sh-shp-survey_js)
  **v1.9.0+**: the `bookingslot` question;
- PHP `intl` extension, for the readable date in emails (without it the date
  stays `2027-01-12`);
- a working mail setup on the server, and the SelfHelp job cron
  (`server/cronjobs/ScheduledJobsQueue.php`) running, or
  the reminders are never sent.

## Install

1. Set the values at the top of `server/db/v1.0.0.sql`:

   | Setting | Meaning |
   |---|---|
   | `@site_url` | Public address with the base path, no slash at the end, e.g. `https://parents.example.org` |
   | `@meet_base` | The Jitsi server; a booking's room is appended |
   | `@from_email` | Sender of all emails |
   | `@team_email`, `@team_name` | The study team; also receives a note for every new booking |

2. Run the migration. **Without the charset flag every umlaut is corrupted:**

   ```
   mysql --default-character-set=utf8mb4 -u root <database> < server/db/v1.0.0.sql
   ```

3. Clear the cache (Admin → Cache → clear all).

4. Give the researcher account the `admin` group, which is the only group
   that sees the booking list.

Re-running is safe but resets the study content: the surveys, the emails, the
researcher texts and the study CSS block are overwritten from `content/`.
Bookings, jobs and other data stay. Copy CMS edits back into `content/` first.

## How it works

| Page | For | Content |
|---|---|---|
| `/interview` | parents (QR code) | consent and email, survey `Interview_Consent` |
| `/interview-booking?sid=…` | parents | the slot choice, survey `Interview_Booking` |
| `/interview-bookings` | researcher (`admin` group) | the booking list with *Absagen* |

Parents are not logged in; they share the guest account. Both surveys use
`auto_session_key`: the first visit gets a session key (`sid`) in the link,
and the consent sends the parent on to the booking page with the same key.
The booking question only lists and books slots for a key with a finished
consent where `consent` is true and `email` is filled, allows one booking per
key, and copies the email into the booking.

A booking is the finished response of the booking survey. Two parents can
never hold the same slot: the server checks the pick when the parent books
and once more under a lock while saving.

### Emails

Form actions on the booking table, texts in `content/emails/`:

| When | To | Text |
|---|---|---|
| booked | parent | `confirmation.md`: date, Jitsi link |
| booked | study team | `team_new_booking.md` |
| 24 h before | parent | `reminder.md`; scheduled at `{{custom_time}}`, which the booking sets |
| cancelled by the researcher | parent | `cancellation.md`: personal link to book again |

### Changing or cancelling a booking

Parents contact the team. The researcher clicks *Absagen* in the booking list:
the row is marked deleted, the slot is free again, the reminder is cancelled
and the parent gets the cancellation with their personal link, where they pick
a new time. The admin data screen cannot delete single rows; use this page.

## Recorded data

| Table | Columns |
|---|---|
| `Interview_Consent` | `consent`, `email`, `email_confirm`, `extra_param_sid` |
| `Interview_Booking` | `interview_slot_start`, `_end` (Swiss time), `_label`, `_room`, `_reminder` (server time), `email`, `extra_param_sid` |

Both tables also carry `response_id`, `_json` and `_meta_*`. The two join on
`extra_param_sid`. Rows without `triggerType = finished` are parents who opened
a page and left. A survey id is its table name and at most 20 characters.

## Editing the study

The database is the live system: the surveys under **Module SurveyJS**, the
emails under **Modules → Forms Actions** (`/admin/formsActions`). Change the free times in the booking
question (days, times, blocked days); existing bookings stay valid. Do not
rename the booking question: its bookings are found by its name.

To change the content for a new install, edit `content/` and rebuild:

```
php content/build_migration.php
```

| File | Contents |
|---|---|
| `content/consent.surveyjs.json` | consent survey |
| `content/booking.surveyjs.json` | booking survey, with the slot rules |
| `content/emails/*.md` | email texts; `%NAME%` are install settings, `{{name}}` booking values |
| `content/study.css` | study CSS, written into the global custom CSS between marker comments |
| `content/bookings_help.md` | help text on the researcher page |
| `content/migration.template.sql` | the migration; `@@SQL:file@@` is replaced by the file's content |

Texts marked `[Platzhalter]` wait for the research team's wording.

## Limits

- The slot list shows every free slot of the whole period; a long period
  makes a long list on a phone.
- One calendar: all slots belong to one interviewer.
- A parent who scans the QR code again starts a new consent and can book a
  second slot; the team sees both in the list.
