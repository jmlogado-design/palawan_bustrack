PALAWAN BUSTRACK — SYSTEM DIAGRAMS
==================================

FILES
  PalawanBusTrack_Diagrams.html   open this first (browser -> Ctrl+P -> Save as PDF)
  svg\                            vector versions — insert into Word / Google Docs and zoom forever
                                  01_erd.svg            1. Entity-Relationship Diagram
                                  02_dfd_level0.svg     2. DFD level 0 (context)
                                  03_dfd_level1.svg     3. DFD level 1 (decomposition)
                                  04_architecture.svg   4. System Architecture
                                  05_flowchart.svg      5. Flowchart
  png\                            the same five at 2200 px wide, for slides / printing
  build_diagrams.py               regenerates every SVG
  build_html.py                   regenerates the HTML from the SVGs

HOW TO PUT THEM IN YOUR PAPER
  * Word / Google Docs: Insert -> Picture -> choose the .svg (best quality).
  * PowerPoint: same, .svg or .png.
  * PDF: open the HTML and print to PDF — each diagram keeps its own page-ish block.

ACCURACY
  Every box, field, timing and screen name was read from the project source
  (lib\models, lib\services, lib\screens, lib\utils) and cross-checked against
  the test suite. The appendix inside the HTML lists the file for each element,
  and the "Rules the diagrams encode" table quotes the constants:
    100 m / 15 s publish · 12–80 km/h clamp · 45 s per stop · 30 s freeze
    7 Firestore collections · 4 route directions · 113 barangays
    fare P2.25/km, P50 terminal fee, P15 minimum
