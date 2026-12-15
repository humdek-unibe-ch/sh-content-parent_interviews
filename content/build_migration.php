<?php
/* This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this
 * file, You can obtain one at https://mozilla.org/MPL/2.0/. */

/**
 * Build server/db/v1.0.0.sql from migration.template.sql: every
 * `@@SQL:<file>@@` becomes the content of content/<file> as a MySQL string
 * literal. JSON sources are checked and written compact.
 *
 * Usage: php content/build_migration.php
 */

$content = __DIR__;
$target = dirname(__DIR__) . '/server/db/v1.0.0.sql';
$template = file_get_contents($content . '/migration.template.sql');

$sql = preg_replace_callback('/@@SQL:([A-Za-z0-9_\/.-]+)@@/', function ($m) use ($content) {
    $path = $content . '/' . $m[1];
    if (!is_file($path)) {
        fwrite(STDERR, "missing source: {$m[1]}\n");
        exit(1);
    }
    $text = str_replace("\r\n", "\n", file_get_contents($path));
    if (substr($m[1], -5) === '.json') {
        $decoded = json_decode($text, true);
        if (!is_array($decoded)) {
            fwrite(STDERR, "invalid JSON: {$m[1]}: " . json_last_error_msg() . "\n");
            exit(1);
        }
        $text = json_encode($decoded, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    }
    return "'" . str_replace(array('\\', "'"), array('\\\\', "''"), $text) . "'";
}, $template);

file_put_contents($target, $sql);
echo "wrote server/db/v1.0.0.sql\n";
