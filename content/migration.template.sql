-- Parent interviews: full install (v1.0.0)
--
-- One migration builds the study from stock SelfHelp parts: the consent and
-- booking surveys, their pages, the researcher's booking list, the emails and
-- the study CSS. It registers no hooks and ships no PHP.
--
-- Requires sh-shp-survey_js v1.9.0+ (the `bookingslot` question).
--
-- Safe to re-run, but it resets the study content: the surveys, the emails,
-- the researcher page texts and the study CSS block are overwritten with the
-- versions in content/. Copy CMS edits back into content/ first.
-- After running: clear the cache (Admin -> Cache -> clear all).
--
-- GENERATED FILE: do not edit by hand, except the settings below. Edit the
-- sources in content/ and run `php content/build_migration.php`.

-- -----------------------------------------------------------------------
-- Settings: set these for the server before running
-- -----------------------------------------------------------------------
-- Public address of this SelfHelp, with its base path (BASE_PATH), no slash
-- at the end. Used for links in emails.
SET @site_url   = 'http://localhost/selfhelp';
-- The Jitsi server; a booking's room is appended to it.
SET @meet_base  = 'https://meet.example.org';
-- Sender of all emails, and the study team's address and name. New bookings
-- are announced to the team address.
SET @from_email = 'noreply@example.org';
SET @team_email = 'team@example.org';
SET @team_name  = '[Platzhalter] Studienteam';

-- -----------------------------------------------------------------------
-- Sources (from content/)
-- -----------------------------------------------------------------------
SET @consent_json = @@SQL:consent.surveyjs.json@@;
SET @booking_json = @@SQL:booking.surveyjs.json@@;
SET @mail_confirmation = @@SQL:emails/confirmation.md@@;
SET @mail_reminder = @@SQL:emails/reminder.md@@;
SET @mail_cancellation = @@SQL:emails/cancellation.md@@;
SET @mail_team = @@SQL:emails/team_new_booking.md@@;
SET @study_css = @@SQL:study.css@@;
SET @bookings_help = @@SQL:bookings_help.md@@;

SET @mail_confirmation = REPLACE(REPLACE(REPLACE(REPLACE(@mail_confirmation, '%MEET_BASE%', @meet_base), '%SITE_URL%', @site_url), '%TEAM_EMAIL%', @team_email), '%TEAM_NAME%', @team_name);
SET @mail_reminder     = REPLACE(REPLACE(REPLACE(REPLACE(@mail_reminder, '%MEET_BASE%', @meet_base), '%SITE_URL%', @site_url), '%TEAM_EMAIL%', @team_email), '%TEAM_NAME%', @team_name);
SET @mail_cancellation = REPLACE(REPLACE(REPLACE(REPLACE(@mail_cancellation, '%MEET_BASE%', @meet_base), '%SITE_URL%', @site_url), '%TEAM_EMAIL%', @team_email), '%TEAM_NAME%', @team_name);
SET @mail_team         = REPLACE(REPLACE(REPLACE(REPLACE(@mail_team, '%MEET_BASE%', @meet_base), '%SITE_URL%', @site_url), '%TEAM_EMAIL%', @team_email), '%TEAM_NAME%', @team_name);

-- -----------------------------------------------------------------------
-- Data tables
--
-- Created up front so the researcher list and the emails can point at the
-- booking table before the first parent books. The surveys save into the
-- table named after their survey id.
-- -----------------------------------------------------------------------
INSERT INTO `dataTables` (`name`, `displayName`) VALUES
    ('Interview_Consent', 'Parent interview – Consent'),
    ('Interview_Booking', 'Parent interview – Booking')
ON DUPLICATE KEY UPDATE `displayName` = VALUES(`displayName`);
SET @t_consent = (SELECT id FROM `dataTables` WHERE `name` = 'Interview_Consent');
SET @t_booking = (SELECT id FROM `dataTables` WHERE `name` = 'Interview_Booking');

-- -----------------------------------------------------------------------
-- Surveys, matched by survey id and overwritten on a re-run. A survey id is
-- also its data table name, at most 20 characters: the column cuts longer ids
-- without an error on a server without strict SQL mode.
-- -----------------------------------------------------------------------
SET @s_consent = (SELECT id FROM `surveys` WHERE `survey_generated_id` = 'Interview_Consent' ORDER BY id LIMIT 1);
INSERT INTO `surveys` (`survey_generated_id`, `config`, `published`, `published_at`)
SELECT 'Interview_Consent', @consent_json, @consent_json, NOW() WHERE @s_consent IS NULL;
SET @s_consent = COALESCE(@s_consent, LAST_INSERT_ID());
UPDATE `surveys` SET `config` = @consent_json, `published` = @consent_json, `published_at` = NOW() WHERE id = @s_consent;

SET @s_booking = (SELECT id FROM `surveys` WHERE `survey_generated_id` = 'Interview_Booking' ORDER BY id LIMIT 1);
INSERT INTO `surveys` (`survey_generated_id`, `config`, `published`, `published_at`)
SELECT 'Interview_Booking', @booking_json, @booking_json, NOW() WHERE @s_booking IS NULL;
SET @s_booking = COALESCE(@s_booking, LAST_INSERT_ID());
UPDATE `surveys` SET `config` = @booking_json, `published` = @booking_json, `published_at` = NOW() WHERE id = @s_booking;

-- -----------------------------------------------------------------------
-- Pages
--
-- `interview` is the address on the QR code: consent and email. It sends the
-- parent on to `interview-booking` with the session key in the link, and the
-- booking question only offers slots for a key with a finished consent.
-- `interview-bookings` is the researcher's list.
-- -----------------------------------------------------------------------
INSERT IGNORE INTO `pages` (`keyword`, `url`, `protocol`, `id_actions`, `is_headless`, `id_type`, `id_pageAccessTypes`)
SELECT t.keyword, t.url, 'GET|POST', '0000000003', t.headless,
       (SELECT id FROM `pageType` WHERE `name` = 'experiment'),
       (SELECT id FROM `lookups` WHERE `type_code` = 'pageAccessTypes' AND `lookup_code` = 'web')
  FROM (SELECT 'interview' AS keyword, '/interview' AS url, 1 AS headless
        UNION ALL SELECT 'interview-booking', '/interview-booking', 1
        UNION ALL SELECT 'interview-bookings', '/interview-bookings', 0) t;

SET @p_consent  = (SELECT id FROM `pages` WHERE `keyword` = 'interview');
SET @p_booking  = (SELECT id FROM `pages` WHERE `keyword` = 'interview-booking');
SET @p_bookings = (SELECT id FROM `pages` WHERE `keyword` = 'interview-bookings');

INSERT INTO `pages_fields_translation` (`id_pages`, `id_fields`, `id_languages`, `content`)
SELECT p.id, f.id, l.id, t.title
  FROM (SELECT 'interview' AS keyword, 'Elterninterview' AS title
        UNION ALL SELECT 'interview-booking', 'Elterninterview – Termin'
        UNION ALL SELECT 'interview-bookings', 'Interview-Buchungen') t
  JOIN `pages` p ON p.keyword = t.keyword
  JOIN `fields` f ON f.name IN ('title', 'label')
  JOIN `languages` l ON l.locale <> 'all'
ON DUPLICATE KEY UPDATE `content` = VALUES(`content`);

-- Parents are not logged in. The guest user belongs to no group, so the open
-- pages need an `acl_users` row for it besides the group grants. The
-- researcher list is for the admin group only.
INSERT IGNORE INTO `acl_groups` (`id_groups`, `id_pages`, `acl_select`, `acl_insert`, `acl_update`, `acl_delete`)
SELECT g.id, p.id, 1, IF(g.name = 'admin', 1, 0), IF(g.name = 'admin', 1, 0), IF(g.name = 'admin', 1, 0)
  FROM `groups` g CROSS JOIN `pages` p
 WHERE p.id IN (@p_consent, @p_booking);
INSERT IGNORE INTO `acl_groups` (`id_groups`, `id_pages`, `acl_select`, `acl_insert`, `acl_update`, `acl_delete`)
SELECT g.id, @p_bookings, 1, 1, 1, 1 FROM `groups` g WHERE g.name = 'admin';
INSERT IGNORE INTO `acl_users` (`id_users`, `id_pages`, `acl_select`, `acl_insert`, `acl_update`, `acl_delete`)
SELECT (SELECT id FROM `users` WHERE `email` = 'guest'), p.id, 1, 0, 0, 0
  FROM `pages` p WHERE p.id IN (@p_consent, @p_booking);

-- -----------------------------------------------------------------------
-- Sections
-- -----------------------------------------------------------------------
INSERT IGNORE INTO `sections` (`id_styles`, `name`, `owner`) VALUES
    (get_style_id('surveyJS'), 'parent-interviews-consent', NULL),
    (get_style_id('surveyJS'), 'parent-interviews-booking', NULL),
    (get_style_id('container'), 'parent-interviews-bookings', NULL),
    (get_style_id('markdown'), 'parent-interviews-bookings-help', NULL),
    (get_style_id('showUserInput'), 'parent-interviews-bookings-list', NULL);
SET @sec_consent = (SELECT id FROM `sections` WHERE `name` = 'parent-interviews-consent');
SET @sec_booking = (SELECT id FROM `sections` WHERE `name` = 'parent-interviews-booking');
SET @sec_bookings = (SELECT id FROM `sections` WHERE `name` = 'parent-interviews-bookings');
SET @sec_help    = (SELECT id FROM `sections` WHERE `name` = 'parent-interviews-bookings-help');
SET @sec_list    = (SELECT id FROM `sections` WHERE `name` = 'parent-interviews-bookings-list');

-- Both surveys get a session key (`sid`) on first open, so parents sharing
-- the guest account each keep their own response. The consent redirect
-- carries the key to the booking page; a template starting with a slash gets
-- BASE_PATH from the plugin.
INSERT INTO `sections_fields_translation` (`id_sections`, `id_fields`, `id_languages`, `id_genders`, `content`) VALUES
    (@sec_consent, get_field_id('survey-js'),        '0000000001', '0000000001', @s_consent),
    (@sec_consent, get_field_id('auto_session_key'), '0000000001', '0000000001', '1'),
    (@sec_consent, get_field_id('redirect_at_end'),  '0000000001', '0000000001', '/interview-booking?sid={{extra_param_sid}}'),
    (@sec_consent, get_field_id('css'),              '0000000001', '0000000001', 'pi-survey'),
    (@sec_booking, get_field_id('survey-js'),        '0000000001', '0000000001', @s_booking),
    (@sec_booking, get_field_id('auto_session_key'), '0000000001', '0000000001', '1'),
    (@sec_booking, get_field_id('css'),              '0000000001', '0000000001', 'pi-survey'),
    (@sec_list,    get_field_id('data_table'),       '0000000001', '0000000001', @t_booking),
    (@sec_list,    get_field_id('is_log'),           '0000000001', '0000000001', '1'),
    (@sec_list,    get_field_id('own_entries_only'), '0000000001', '0000000001', '0')
ON DUPLICATE KEY UPDATE `content` = VALUES(`content`);

-- Researcher texts, the same German text in every language.
INSERT INTO `sections_fields_translation` (`id_sections`, `id_fields`, `id_languages`, `id_genders`, `content`)
SELECT t.id_sections, get_field_id(t.field), l.id, '0000000001', t.content
  FROM (SELECT @sec_help AS id_sections, 'text_md' AS field, @bookings_help AS content
        UNION ALL SELECT @sec_list, 'label_delete', 'Absagen'
        UNION ALL SELECT @sec_list, 'delete_title', 'Termin absagen'
        UNION ALL SELECT @sec_list, 'delete_content', 'Die Buchung wird gelöscht und ihre Erinnerung gestrichen. Die Eltern erhalten eine Absage mit dem Link, über den sie einen neuen Termin wählen können.'
        -- Status first: the table header joins the keys of all rows, and a
        -- row without a booking has only the status, so any other order
        -- shifts the values of booked rows under the wrong headings.
        UNION ALL SELECT @sec_list, 'fields_map', '{"triggerType": "Status", "interview_slot_label": "Termin", "email": "E-Mail", "interview_slot_room": "Raum"}') t
  JOIN `languages` l ON l.locale <> 'all'
ON DUPLICATE KEY UPDATE `content` = VALUES(`content`);

INSERT INTO `sections_fields_translation` (`id_sections`, `id_fields`, `id_languages`, `id_genders`, `content`) VALUES
    (@sec_bookings, get_field_id('css'),      '0000000001', '0000000001', 'pi-bookings py-4 px-4'),
    (@sec_bookings, get_field_id('is_fluid'), '0000000001', '0000000001', '1')
ON DUPLICATE KEY UPDATE `content` = VALUES(`content`);

INSERT INTO `sections_hierarchy` (`parent`, `child`, `position`) VALUES
    (@sec_bookings, @sec_help, 0),
    (@sec_bookings, @sec_list, 10)
ON DUPLICATE KEY UPDATE `position` = VALUES(`position`);

INSERT INTO `pages_sections` (`id_pages`, `id_sections`, `position`) VALUES
    (@p_consent, @sec_consent, 0),
    (@p_booking, @sec_booking, 0),
    (@p_bookings, @sec_bookings, 0)
ON DUPLICATE KEY UPDATE `position` = VALUES(`position`);

-- -----------------------------------------------------------------------
-- Emails (form actions on the booking table)
--
-- Times come from the booking: the reminder job is scheduled at
-- `{{custom_time}}`, which the booking question sets 24 h before the slot.
-- A researcher's delete cancels the reminder and sends the cancellation.
-- -----------------------------------------------------------------------
SET @trigger_finished = (SELECT id FROM `lookups` WHERE `type_code` = 'actionTriggerTypes' AND `lookup_code` = 'finished');
SET @trigger_deleted  = (SELECT id FROM `lookups` WHERE `type_code` = 'actionTriggerTypes' AND `lookup_code` = 'deleted');

SET @action_confirmation = JSON_OBJECT('target_groups', false, 'blocks', JSON_ARRAY(JSON_OBJECT(
    'block_name', 'confirmation', 'jobs', JSON_ARRAY(
        JSON_OBJECT('job_name', 'confirmation to the parent', 'job_type', 'notification',
            'schedule_time', JSON_OBJECT('job_schedule_types', 'immediately'),
            'notification', JSON_OBJECT('notification_types', 'email', 'from_email', @from_email, 'from_name', @team_name,
                'reply_to', @team_email, 'recipient', '{{email}}', 'subject', 'Ihr Interviewtermin',
                'body', @mail_confirmation, 'attachments', JSON_ARRAY())),
        JSON_OBJECT('job_name', 'new booking to the team', 'job_type', 'notification',
            'schedule_time', JSON_OBJECT('job_schedule_types', 'immediately'),
            'notification', JSON_OBJECT('notification_types', 'email', 'from_email', @from_email, 'from_name', @team_name,
                'reply_to', @team_email, 'recipient', @team_email, 'subject', 'Neue Interview-Buchung',
                'body', @mail_team, 'attachments', JSON_ARRAY()))))));
SET @action_reminder = JSON_OBJECT('target_groups', false, 'blocks', JSON_ARRAY(JSON_OBJECT(
    'block_name', 'reminder', 'jobs', JSON_ARRAY(
        JSON_OBJECT('job_name', 'reminder to the parent', 'job_type', 'notification',
            'schedule_time', JSON_OBJECT('job_schedule_types', 'on_fixed_datetime', 'custom_time', '{{custom_time}}'),
            'notification', JSON_OBJECT('notification_types', 'email', 'from_email', @from_email, 'from_name', @team_name,
                'reply_to', @team_email, 'recipient', '{{email}}', 'subject', 'Erinnerung: Ihr Interview morgen',
                'body', @mail_reminder, 'attachments', JSON_ARRAY()))))));
SET @action_cancellation = JSON_OBJECT('target_groups', false, 'blocks', JSON_ARRAY(JSON_OBJECT(
    'block_name', 'cancellation', 'jobs', JSON_ARRAY(
        JSON_OBJECT('job_name', 'cancellation to the parent', 'job_type', 'notification',
            'schedule_time', JSON_OBJECT('job_schedule_types', 'immediately'),
            'notification', JSON_OBJECT('notification_types', 'email', 'from_email', @from_email, 'from_name', @team_name,
                'reply_to', @team_email, 'recipient', '{{email}}', 'subject', 'Ihr Interviewtermin ist abgesagt',
                'body', @mail_cancellation, 'attachments', JSON_ARRAY()))))));

-- Matched by name and overwritten on a re-run; the ids stay, so jobs already
-- scheduled keep their link to the action.
INSERT INTO `formActions` (`name`, `id_formProjectActionTriggerTypes`, `config`, `id_dataTables`)
SELECT t.name, t.trig, t.config, @t_booking
  FROM (SELECT 'parent-interviews-confirmation' AS name, @trigger_finished AS trig, @action_confirmation AS config
        UNION ALL SELECT 'parent-interviews-reminder', @trigger_finished, @action_reminder
        UNION ALL SELECT 'parent-interviews-cancellation', @trigger_deleted, @action_cancellation) t
 WHERE NOT EXISTS (SELECT 1 FROM `formActions` fa WHERE fa.name = t.name);
UPDATE `formActions` SET `config` = @action_confirmation, `id_dataTables` = @t_booking, `id_formProjectActionTriggerTypes` = @trigger_finished WHERE `name` = 'parent-interviews-confirmation';
UPDATE `formActions` SET `config` = @action_reminder, `id_dataTables` = @t_booking, `id_formProjectActionTriggerTypes` = @trigger_finished WHERE `name` = 'parent-interviews-reminder';
UPDATE `formActions` SET `config` = @action_cancellation, `id_dataTables` = @t_booking, `id_formProjectActionTriggerTypes` = @trigger_deleted WHERE `name` = 'parent-interviews-cancellation';

-- -----------------------------------------------------------------------
-- Study CSS, in the global custom CSS (Admin -> CSS)
--
-- Kept between two marker comments: a re-run replaces only this block, and
-- CSS added outside it stays.
-- -----------------------------------------------------------------------
SET @css_page = (SELECT id FROM `pages` WHERE `keyword` = 'sh_global_css');
SET @css_block = CONCAT('/* parent-interviews:start */\n', @study_css, '/* parent-interviews:end */');
INSERT INTO `pages_fields_translation` (`id_pages`, `id_fields`, `id_languages`, `content`)
VALUES (@css_page, get_field_id('custom_css'), '0000000001', @css_block)
ON DUPLICATE KEY UPDATE `content` = CONCAT(
    TRIM(REGEXP_REPLACE(`content`, '(?s)/\\* parent-interviews:start \\*/.*?/\\* parent-interviews:end \\*/', '')),
    '\n', VALUES(`content`));
