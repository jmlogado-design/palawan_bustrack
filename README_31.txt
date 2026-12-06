ROUND 31 — the report now exports a real Excel file (.xlsx), not CSV
====================================================================

WHAT YOU ASKED FOR
  "dont make it csv file, instead make it excel file but in full data with graph"

  The "Copy as CSV" icon at the top of Reports & Analytics is gone. In its place
  is an **Excel** button that writes a real .xlsx workbook and saves it:

    web (Chrome admin)  -> normal browser download
    phone (Android)     -> a real file; the snackbar prints the exact path

NO NEW PACKAGE
  An .xlsx is a ZIP full of XML, and both are plain Dart, so the file is written
  by hand: lib/utils/xlsx_writer.dart. Nothing was added to pubspec.yaml, no
  plugin, no Blaze cost. It works on web and on the phone with the same code.

WHAT IS IN THE WORKBOOK — 6 sheets, 2 charts
--------------------------------------------
1. Summary      Title, range, generated timestamp, then the key figures:
                passengers 60 · bookings 60 · cancelled 0 · departures 4 ·
                average per departure 15.0 · fare collected · discounted
                passengers and share · peak booking hour.
                Then the fare-category table (Regular 41 · Student 12 ·
                Senior 6 · PWD 1) with counts and shares.
                ** Two native Excel charts sit to the right of this block:
                   - a column chart "Passengers per day" (or per hour, for the
                     Today range) driven by the Trend sheet
                   - a pie chart "Passengers by fare category"
                They are real Excel charts (editable, not screenshots), so you
                can change the type, colours or data range inside Excel.

2. Trend        date (or hour for "Today") · regular · student · senior · PWD ·
                passengers · revenue · departures, one row per day, plus a
                TOTAL row. This is the table behind the column chart.

3. Departures   first boarding time · bus plate · route · passengers ·
                revenue · bookings · time source ("first boarding" or
                "logged trip start"). One row per bus per day — the same rule
                the tab uses, so no departure minute is invented.

4. Hourly       00:00 to 23:00, passengers per hour, peak hour flagged.

5. Bookings     ** THE FULL DATA ** one row per reservation, 15 columns:
                booked at · date · time · bus · route · passenger name ·
                passenger id · type (Regular/Student/Senior/PWD) · seats ·
                seat numbers · from barangay · to barangay · km · fare ·
                status (Confirmed / Cancelled).
                Cancelled bookings are kept and marked, never silently dropped.

6. Activity     the activity_logs feed, newest first (when · action) — the same
                lines the tab shows at the bottom.

FORMATTING
  Blue header row, frozen header (except Summary), sensible column widths,
  fares as #,##0.00, shares as percentages.

HOW TO USE IT
  Admin -> Reports & Analytics -> pick a range (30 days shows the beta data) ->
  press **Excel** -> the file downloads as
      bustrack_report_month_20261103_1030.xlsx
  Open it in Excel, LibreOffice, Google Sheets or WPS. The two charts are on the
  Summary sheet, top right.

FILES IN THIS ZIP  (copy over C:\dev\palawan_bustrack)
------------------------------------------------------
  lib\utils\xlsx_writer.dart            NEW  the .xlsx writer (ZIP + XML + charts)
  lib\utils\report_xlsx.dart            NEW  the six sheets and the two charts
  lib\utils\file_save.dart              NEW  picks the right saver at build time
  lib\utils\file_save_web.dart          NEW  browser download (dart:html)
  lib\utils\file_save_io.dart           NEW  real file on Android/iOS/desktop
  lib\utils\file_save_stub.dart         NEW  fallback that reports it cannot save
  lib\screens\admin\logs_tab.dart       REPLACED  the CSV button became "Excel"
  test\round31_test.dart                NEW  16 tests
  README_31.txt                         this file

  `lib\screens\admin\logs_tab.dart` is a full-file replacement of the round-28
  version. Differences: two imports, ReportsView gained an optional
  `reservations` list (the Bookings sheet needs the raw rows), _Header passes it
  through, the copy-CSV icon became the Excel button, and _copyCsv() is gone.
  reportToCsv() in lib\utils\analytics.dart was left untouched, so your existing
  test\round28_test.dart still passes — nothing calls it from the UI any more.

APPLY (one statement, PowerShell 5.1)
-------------------------------------
  & { $d="$env:USERPROFILE\Documents\Downloads"; $z=Get-ChildItem -Path $d -Filter 'round31_admin_excel*.zip' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1; if(-not $z){Write-Host "No round31_admin_excel*.zip in $d - download it again." -ForegroundColor Red; return}; Write-Host ("Using " + $z.Name + " (" + $z.Length + " bytes)") -ForegroundColor Cyan; $dst="C:\dev\palawan_bustrack"; if(-not (Test-Path $dst)){Write-Host "Project folder not found: $dst" -ForegroundColor Red; return}; Expand-Archive -Path $z.FullName -DestinationPath $dst -Force; foreach($f in @("lib\utils\xlsx_writer.dart","lib\utils\report_xlsx.dart","lib\utils\file_save.dart","lib\utils\file_save_web.dart","lib\utils\file_save_io.dart","lib\utils\file_save_stub.dart","lib\screens\admin\logs_tab.dart","test\round31_test.dart")){ $p=Join-Path $dst $f; if(Test-Path $p){ Write-Host ("OK      " + $f) -ForegroundColor Green } else { Write-Host ("MISSING " + $f) -ForegroundColor Red } }; Write-Host "NEXT:  flutter run -d chrome --web-port 8080" -ForegroundColor Cyan }

VERIFY YOURSELF
---------------
  flutter test test\round31_test.dart     -> 16 tests, All tests passed
  flutter analyze                          -> no new issues in the new files
  flutter run -d chrome --web-port 8080    -> Admin -> Reports -> Excel

WHAT I CHECKED HERE
-------------------
  * 16 new tests: the ZIP parts Excel requires, the six sheet names, the two
    native chart parts and their ranges, the numbers (60 passengers, 32/28 per
    day, 4 departures, fare total, 41/12/6/1), the full Bookings sheet (60 rows,
    60 distinct passengers and ids, fares adding up), cancelled rows kept and
    marked, an empty range still producing a valid file, XML escaping, the file
    writer actually writing bytes, and the button itself (tap -> snackbar ->
    real .xlsx on disk).
  * the full harness suite: 389 tests, All tests passed (373 before + 16).
  * rendered the tab at 412 px and 1400 px and looked at it: the button reads
    "Excel" next to the title (screenshots\round31_reports_phone.png and
    _desktop.png).
  * ** the generated file was opened with a second, independent xlsx reader **
    (Python openpyxl, not my own code): it loads without repair, reports the six
    sheets, 60 booking rows, both charts, and the Summary values 60 / 60 / 0 / 4
    / 15.0 / 8431.47 / 19 / 31.67%. A sample is in the workspace as
    bustrack_report_demo.xlsx if you want to look before applying.

ONE HONEST CAVEAT
  I validated the workbook with a second reader, not with Microsoft Excel
  itself. If Excel ever greets you with "we found a problem with some content",
  tell me the part it names and I will fix it in the next pass — the writer is a
  single self-contained file, so a fix is one file.
