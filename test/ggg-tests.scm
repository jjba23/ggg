;; ggg: guile glyph generator
;;
;; Spdx-License-Identifier: MIT
;; Copyright © Josep Bigorra <jjbigorra@gmail.com>

;; Commentary:
;;
;; Test suite for ggg, run it with:
;;
;;   guile -L ./src ./test/ggg-tests.scm
;;
;; or through Maak:
;;
;;   maak test

(use-modules (ice-9 regex)
             (ice-9 textual-ports)
             (srfi srfi-1)
             (srfi srfi-13)
             (srfi srfi-64)
             (web request)
             (web response)
             (web uri)
             (ggg colors)
             (ggg gallery)
             (ggg glyph)
             (ggg logo)
             (ggg main)
             (ggg prelude)
             (ggg server)
             (ggg sxml)
             (ggg style)
             (ggg svg)
             (ggg version))

(define project-root
  (canonicalize-path
   (string-append (dirname (current-filename)) "/..")))

(define resources
  (string-append project-root "/resources"))

(define fixtures
  (string-append project-root "/test/fixtures"))

(define (temp-directory)
  "The system temporary directory, never #f. Falling back keeps tests from
creating a literal #f/ directory in the project root when TMPDIR is unset."
  (let ((tmpdir (getenv "TMPDIR")))
    (if (and tmpdir (not (string-null? tmpdir)))
        tmpdir
        "/tmp")))

(define (sxml->string* tree)
  (call-with-output-string
   (lambda (port)
     (sxml->xml tree port))))

(define (count-substring needle haystack)
  (let loop ((start 0) (count 0))
    (let ((found (string-contains haystack needle start)))
      (if found
          (loop (+ found (string-length needle)) (+ count 1))
          count))))

(define (svg-attribute logo name)
  "Read an attribute of a logo's outer svg element."
  (let* ((attribute-group (assoc '@ (cdr logo)))
         (attribute (and attribute-group
                         (assoc name (cdr attribute-group)))))
    (and attribute (cadr attribute))))

(test-begin "ggg")
(define runner (test-runner-current))

;; ====== Named colors ======

(test-group "colors"
  (test-equal "catppuccin colors resolve to their hex values"
    "#f38ba8"
    (resolve-color 'catppuccin-mocha-red))
  (test-equal "every theme family is available"
    '(catppuccin-mocha catppuccin-macchiato catppuccin-frappe catppuccin-latte
      doom-one doom-one-light dracula dracula-alucard
      solarized-dark solarized-light modus-operandi modus-vivendi)
    (theme-names))
  (test-equal "doom colors resolve to their hex values"
    "#51afef"
    (resolve-color 'doom-one-blue))
  (test-equal "dracula colors resolve to their hex values"
    "#bd93f9"
    (resolve-color 'dracula-purple))
  (test-equal "solarized colors resolve to their hex values"
    "#fdf6e3"
    (resolve-color 'solarized-light-base3))
  (test-equal "modus colors resolve to their hex values"
    "#44bc44"
    (resolve-color 'modus-vivendi-green))
  (test-assert "every color is named after its theme"
    (every (lambda (theme)
             (every (lambda (name)
                      (string-prefix? (string-append (symbol->string theme) "-")
                                      (symbol->string name)))
                    (theme-color-names theme)))
           (theme-names)))
  (test-equal "no two themes share a color name"
    (length named-colors)
    (length (delete-duplicates (map car named-colors))))
  (test-assert "every palette color is a valid color"
    (every (lambda (entry) (not (color-error (cdr entry))))
           named-colors))
  (test-equal "colors are grouped by theme for display"
    (map symbol->string (theme-names))
    (map car (colors-by-theme)))
  (test-equal "hex strings pass through"
    "#abcdef"
    (resolve-color "#abcdef"))
  (test-assert "short hex strings are valid"
    (not (color-error "#fff")))
  (test-assert "invalid hex colors are reported"
    (color-error "#12345"))
  (test-assert "unknown color names are reported"
    (color-error 'not-a-color))
  (test-assert "colors without a theme are not accepted"
    (color-error 'red))
  (test-assert "unknown color names get a suggestion"
    (string-contains (color-error 'catppuccin-mocha-surfce2)
                     "catppuccin-mocha-surface2"))
  (test-assert "error messages can carry a context"
    (string-contains (color-error 'nope #:context "glyph 'x', section 1")
                     "glyph 'x', section 1")))

;; ====== Geometry ======

(test-group "geometry"
  (test-assert "the badge scale is 9.18% (6%, then a further 3%)"
    (< (abs (- badge-scale 1.0918)) 1e-9))
  (test-equal "the default geometry is scaled and kept to two decimals"
    '(21.84 15.29 6.55 15.29 3.28 3.28 12.01)
    (list (scaled 20) (scaled 14) (scaled 6) (scaled 14)
          (scaled 3) (scaled 3) (scaled 11)))
  (test-equal "coordinates built from scaled dimensions stay short"
    67.74
    (rounded (- 71.02 (scaled 3))))
  (test-equal "text is measured at the unscaled font size, then scaled"
  ;; "Scheme" is 39.9px of glyphs at 11px, plus 5px of padding each side.
    54
    (length-for-text "Scheme" #:font-size 11)))

;; ====== Version ======

(test-group "version"
  (test-assert "the version is a three-part version number"
    (string-match "^[0-9]+\\.[0-9]+\\.[0-9]+$" ggg-version))
  (test-equal "the version banner names ggg and the version"
    (string-append "ggg " ggg-version)
    (ggg-version-string))
  (test-assert "`ggg --version' prints the version, license and homepage"
    (let ((printed (call-with-output-string print-version)))
      (and (string-contains printed (ggg-version-string))
           (string-contains printed (string-append "License: " ggg-license))
           (string-contains printed (string-append "Homepage: " ggg-homepage)))))
  (test-equal "the homepage is the GitHub repository"
    "https://github.com/jjba23/ggg"
    ggg-homepage)
  (test-assert "the version source is what `maak release' rewrites"
    (file-exists? (string-append project-root "/src/ggg/version.scm"))))

;; ====== Logos ======

(test-group "logos"
  (test-assert "unknown logos return #f"
    (not (get-logo-sxml 'no-such-logo #:resources resources)))
  (test-assert "the shipped logos are listed"
    (every (lambda (name)
             (member (symbol->string name) (logo-names #:resources resources)))
           '(emacs gear ggg ggg-warm guix rust scala)))

  (test-assert "the ggg glyph logo is white so it works inside a badge"
    (let ((contents (call-with-input-file
                        (logo-file-path 'ggg #:resources resources)
                      get-string-all)))
      (and (string-contains contents "#ffffff")
           (not (string-contains contents "linearGradient"))
           (not (string-contains contents "#3b2a24")))))

  (test-group "logo discovery"
    (test-equal "only .svg files count as logos"
      '()
      (logo-names #:resources (string-append fixtures "/raw-paths")))

    (test-assert "every listed logo has an svg file on disk"
      (every (lambda (name)
               (string-suffix? ".svg"
                               (or (logo-file-path name #:resources resources)
                                   "")))
             (logo-names #:resources resources)))

    (test-assert "files that are not svg documents are not logos"
      (not (logo-file-path 'legacy-path
                           #:resources (string-append fixtures "/raw-paths"))))

    (test-equal "leftover svg-paths files are detected"
      '("gear" "rust")
      (legacy-svg-paths #:resources (string-append fixtures "/legacy-paths")))

    (test-equal "a resources directory without svg-paths has none"
      '()
      (legacy-svg-paths #:resources (string-append fixtures "/raw-paths"))))


  (test-group "full svg documents"
    (let* ((logo (get-logo-sxml 'multi-part #:resources fixtures))
           (xml (sxml->string* logo)))
      (test-equal "the logo viewBox is kept"
        "0 0 32 32"
        (svg-attribute logo 'viewBox))
      (test-equal "the badge decides the logo size"
        15.29
        (svg-attribute logo 'width))
      (test-equal "a stray x/y in the logo document is ignored"
        '(3.28 3.28)
        (list (svg-attribute logo 'x) (svg-attribute logo 'y)))
      (test-assert "the svg namespace is declared"
        (string-contains xml "xmlns=\"http://www.w3.org/2000/svg\""))
      (test-assert "every shape of the logo is kept"
        (and (string-contains xml "<path")
             (string-contains xml "<circle")
             (string-contains xml "<use")))
      (test-assert "gradients and defs survive"
        (and (string-contains xml "linearGradient")
             (string-contains xml "url(#multi-part-gradient)")))
      (test-assert "groups with transforms survive"
        (string-contains xml "translate(0 2)"))
      (test-assert "xlink attributes keep their prefix"
        (string-contains xml "xlink:href"))
      (test-assert "the xlink namespace is declared"
        (string-contains xml "xmlns:xlink"))
      (test-assert "foreign namespace metadata is dropped"
        (not (string-contains xml "inkscape"))))))

;; ====== Glyph validation ======

(define valid-glyph
  `((sections ((background . catppuccin-mocha-surface2)
               (text . "Scheme")
               (color . catppuccin-mocha-text)
               (logo . lambda))
              ((background . catppuccin-mocha-peach) (text . "Guile") (color . catppuccin-mocha-text)))
    (id . scheme-guile-test)))

(define broken-glyph
  `((sections ((background . not-a-color)
               (text . "Broken")
               (color . catppuccin-mocha-text)
               (logo . no-such-logo)))
    (id . broken-test)
    (height . tall)))

(test-group "validation"
  (test-equal "a valid glyph has no problems"
    '()
    (validate-glyph valid-glyph #:resources resources))

  (test-assert "unknown colors are reported"
    (any (lambda (problem) (string-contains problem "not-a-color"))
         (validate-glyph broken-glyph #:resources resources)))

  (test-assert "unknown logos are reported"
    (any (lambda (problem) (string-contains problem "unknown logo 'no-such-logo'"))
         (validate-glyph broken-glyph #:resources resources)))

  (test-assert "non-numeric settings are reported"
    (any (lambda (problem) (string-contains problem "must be a number"))
         (validate-glyph broken-glyph #:resources resources)))

  (test-assert "malformed settings suggest the dotted pair syntax"
    (any (lambda (problem) (string-contains problem "(background . value)"))
         (validate-glyph `((sections ((background "#555")
                                      (text . "x")
                                      (color . catppuccin-mocha-text)))
                           (id . malformed))
                         #:resources resources)))

  (test-equal "badges may have more than three sections"
    '()
    (validate-glyph `((sections ((background . catppuccin-mocha-surface2) (text . "1") (color . catppuccin-mocha-text))
                                ((background . catppuccin-mocha-surface2) (text . "2") (color . catppuccin-mocha-text))
                                ((background . catppuccin-mocha-surface2) (text . "3") (color . catppuccin-mocha-text))
                                ((background . catppuccin-mocha-surface2) (text . "4") (color . catppuccin-mocha-text))
                                ((background . catppuccin-mocha-surface2) (text . "5") (color . catppuccin-mocha-text)))
                      (id . five))
                    #:resources resources))

  (test-assert "a glyph without sections is reported"
    (any (lambda (problem) (string-contains problem "has no sections"))
         (validate-glyph '((id . empty)) #:resources resources)))

  (test-assert "missing text labels are reported"
    (any (lambda (problem) (string-contains problem "missing a text label"))
         (validate-glyph `((sections ((background . catppuccin-mocha-surface2) (color . catppuccin-mocha-text)))
                           (id . no-text))
                         #:resources resources)))

  (test-assert "ids that cannot be file names are reported"
    (any (lambda (problem) (string-contains problem "cannot be used as a file name"))
         (validate-glyph `((sections ((background . catppuccin-mocha-surface2)
                                      (text . "x")
                                      (color . catppuccin-mocha-text)))
                           (id . "../escape"))
                         #:resources resources)))

  (test-assert "duplicate ids are reported"
    (any (lambda (problem) (string-contains problem "reuses the id"))
         (validate-glyphs (list valid-glyph valid-glyph) #:resources resources)))

  (test-assert "an empty configuration is reported"
    (pair? (validate-glyphs '() #:resources resources))))

;; ====== Rendering ======

(test-group "rendering"
  (let* ((xml (sxml->string* (mk-glyph valid-glyph #:resources resources))))
    ;; The badge is rendered from the glyph defined above, using named theme
    ;; colors, a named logo and defaults for every other setting.
    (test-assert "theme colors are resolved to hex values"
      (and (string-contains xml "fill=\"#585b70\"")
           (string-contains xml "fill=\"#fab387\"")
           (string-contains xml "fill=\"#cdd6f4\"")))
    (test-assert "badge text is rendered"
      (and (string-contains xml ">Scheme<")
           (string-contains xml ">Guile<")))
    ;; Compare against the logo file itself: the inlined logo keeps whatever
    ;; viewBox the file declares, so tuning a logo never breaks this check.
    (test-assert "logos are inlined into the badge"
      (let* ((path (logo-file-path 'lambda #:resources resources))
             (svg (call-with-input-file path get-string-all))
             (start (string-contains svg "viewBox=\""))
             (box (and start
                       (let ((end (string-index svg #\" (+ start 9))))
                         (and end (substring svg (+ start 9) end))))))
        (and box (not (string-null? box))
             (string-contains xml (format #f "viewBox=\"~a\"" box)))))
    (test-assert "the badge id becomes the svg id"
      (string-contains xml "id=\"scheme-guile-test\""))
    ;; Badges follow the compact shields.io geometry -- 20px high, 11px text,
    ;; 5px of padding per side and 3.5px rounded corners -- drawn 9.18% larger.
    (test-assert "badges are 21.84px high with 3.82px corners"
      (and (string-contains xml "height=\"21.84\"")
           (string-contains xml "rx=\"3.82\"")))
    (test-assert "badge text sits at y=15.29 for a 12.01px font"
      (and (string-contains xml "font-size=\"12.01\"")
           (string-contains xml "y=\"15.29\"")))
    (test-assert "text width is tight like shields.io, scaled up"
      ;; 18.57px logo area, then 10px of padding plus the measured text per
      ;; section, all scaled by the badge scale.
      (string-contains xml "width=\"111.57\" height=\"21.84\""))
    (test-assert "the first label is centered after the logo gap"
      (string-contains xml "x=\"46.0\" y=\"15.29\">Scheme<")))

  (let* ((glyph `((sections ((background . catppuccin-mocha-surface2)
                             (text . "Complex")
                             (color . catppuccin-mocha-text)
                             (logo . sparkle)))
                  (id . complex-logo-test)))
         (xml (sxml->string* (mk-glyph glyph #:resources resources))))
    (test-assert "a badge can use a gradient logo"
      (and (string-contains xml "linearGradient")
           (string-contains xml "url(#sparkle-shine)"))))

  (let* ((glyph `((sections ((background . catppuccin-mocha-surface2) (text . "one") (color . catppuccin-mocha-text))
                            ((background . catppuccin-mocha-red) (text . "two") (color . catppuccin-mocha-text))
                            ((background . catppuccin-mocha-surface2) (text . "three") (color . catppuccin-mocha-text))
                            ((background . catppuccin-mocha-red) (text . "four") (color . catppuccin-mocha-text))
                            ((background . catppuccin-mocha-surface2) (text . "five") (color . catppuccin-mocha-text)))
                  (id . five-parts)))
         (xml (sxml->string* (mk-glyph glyph #:resources resources))))
    (test-assert "every part of a five-part badge is rendered"
      (every (lambda (text) (string-contains xml (format #f ">~a<" text)))
             '("one" "two" "three" "four" "five")))
    (test-assert "a five-part badge has a background and a seam per part"
      (= 13 (count-substring "<rect " xml))))

  (let* ((glyph `((sections ((background . catppuccin-mocha-surface2)
                             (text . "Complex")
                             (color . catppuccin-mocha-text)
                             (logo . sparkle)))
                  (id . complex-logo-test)))
         (xml (sxml->string* (mk-glyph glyph #:resources resources))))
    (test-assert "a badge can use a gradient logo"
      (and (string-contains xml "linearGradient")
           (string-contains xml "url(#sparkle-shine)")))))

;; ====== Styles ======

(test-group "styles"
  (define (glyph-with-style style)
    (append valid-glyph `((style . ,style))))

  (define (render-style style)
    (sxml->string* (mk-glyph (glyph-with-style style) #:resources resources)))

  (define (canvas-attribute badge attribute)
    "ATTRIBUTE of BADGE as a number, whether it is still SXML or a string.
MK-GLYPH returns a list holding the svg element."
    (let* ((element (if (and (pair? badge) (eq? 'svg (car badge)))
                        badge
                        (car badge)))
           (value (svg-attribute element attribute)))
      (cond
        ((number? value) value)
        ((string? value) (string->number value))
        (else #f))))

  (define (canvas-width badge)
    (canvas-attribute badge 'width))

  (define (canvas-height badge)
    (canvas-attribute badge 'height))

  (test-equal "every style is listed"
    '(flat square shadow plastic frosted-glass material frutiger neon
      crystal crystal-mono)
    style-names)

  (test-equal "style names accept friendly spellings"
    '(frosted-glass frosted-glass flat flat neon crystal crystal crystal-mono)
    (map style-name '("frosted glass" frosted_glass default plain neo
                      "Crystal" crystal "crystal mono")))

  (test-assert "unknown styles are not accepted"
    (not (style-name 'glassy)))

  (test-assert "a flat badge has no decorations at all"
    (let ((xml (render-style 'flat)))
      (and (not (string-contains xml "<defs"))
           (not (string-contains xml "<filter"))
           (not (string-contains xml "transform=")))))

  (test-assert "square corners drop the corner radius"
    (string-contains (render-style 'square) "rx=\"0\" ry=\"0\""))

  (test-assert "a shadow keeps the flat canvas so badge rows stay aligned"
    (let ((xml (render-style 'shadow)))
      (and (string-contains xml "url(#ggg-scheme-guile-test-shade)")
           (string-contains xml "url(#ggg-scheme-guile-test-highlight)")
           ;; The shadow is painted inside the badge, not around it.
           (not (string-contains xml "<filter")))))

  (test-assert "plastic adds a clipped gloss and an inner bevel"
    (let ((xml (render-style 'plastic)))
      (and (string-contains xml "<clipPath")
           (string-contains xml "url(#ggg-scheme-guile-test-gloss)")
           (string-contains xml "stroke=\"#ffffff\""))))

  (test-assert "frosted glass adds a frost sheen and a hairline border"
    (let ((xml (render-style 'frosted-glass)))
      (and (string-contains xml "url(#ggg-scheme-guile-test-frost)")
           (string-contains xml "<ellipse")
           (string-contains xml "stroke-opacity=\"0.3\""))))

  (test-assert "material adds a sheen and an inner elevation shade"
    (let ((xml (render-style 'material)))
      (and (string-contains xml "url(#ggg-scheme-guile-test-sheen)")
           (string-contains xml "stroke-opacity=\"0.12\""))))

  (test-assert "frutiger rounds the corners much more and tints the glass"
    (let ((xml (render-style 'frutiger)))
      (and (string-contains xml "rx=\"6.0\"")
           (string-contains xml "url(#ggg-scheme-guile-test-sky)")
           (string-contains xml "url(#ggg-scheme-guile-test-gloss)"))))

  (test-assert "neon draws dark plates with crisp glowing outlines and bright text"
    (let ((xml (render-style 'neon)))
      (and (string-contains xml "url(#ggg-scheme-guile-test-glow)")
           (string-contains xml "stroke-width=\"1.4\"")
           (string-contains xml "stroke-width=\"0.9\"")
           ;; Text is brightened instead of blurred, so it stays legible.
           (not (string-contains xml "text-glow"))
           (not (string-contains xml "fill=\"#cdd6f4\""))
           ;; The section backgrounds are darkened into plates, so the
           ;; original background color survives only as an outline.
           (not (string-contains xml "fill=\"#585b70\"")))))

  (define (first-attribute-value xml attribute)
    "The value of the first ATTRIBUTE=\"...\" in XML, as a string."
    (let ((match (string-match (format #f "~a=\"([^\"]*)\"" attribute) xml)))
      (and match (match:substring match 1))))

  (test-assert "crystal rounds the plate further than the default corners"
    (let ((crystal (string->number (first-attribute-value (render-style 'crystal) "rx")))
          (flat (string->number (first-attribute-value (render-style 'flat) "rx"))))
      (and crystal flat (> crystal flat))))

  (test-assert "crystal blurs a warm light behind the frosted plate"
    (let ((xml (render-style 'crystal)))
      (and (string-contains xml "url(#ggg-scheme-guile-test-warm)")
           (string-contains xml "url(#ggg-scheme-guile-test-cool)")
           ;; The light is what blurs, so a soft glow reads through the frost.
           (string-contains xml "filter=\"url(#ggg-scheme-guile-test-soften)\"")
           (string-contains xml "url(#ggg-scheme-guile-test-frost)"))))

  (test-assert "crystal rims the glass with a bright hairline and softens the text"
    (let ((xml (render-style 'crystal)))
      (and (string-contains xml "stroke=\"#ffffff\"")
           (string-contains xml "filter=\"url(#ggg-scheme-guile-test-text-shadow)\""))))

  (test-assert "crystal sets its labels in the system sans stack"
    (string-contains (render-style 'crystal)
                     "font-family=\"-apple-system, 'SF Pro Text'"))

  (test-assert "crystal-mono sets its labels in a monospace stack"
    (let ((xml (render-style 'crystal-mono)))
      (and (string-contains xml "font-family=\"'SF Mono', ui-monospace")
           ;; Only the type changes: the glass is the same one.
           (string-contains xml "url(#ggg-scheme-guile-test-frost)"))))

  (test-assert "crystal-mono shrinks its type to the box the sans widths measured"
    (let ((sans (first-attribute-value (render-style 'crystal) "font-size"))
          (mono (first-attribute-value (render-style 'crystal-mono) "font-size")))
      (and sans mono
           ;; A monospace advance is a tenth wider than an average sans one.
           (< (string->number mono) (string->number sans)))))

  (test-assert "every style keeps the exact flat canvas, so a row stays aligned"
    (let* ((flat (mk-glyph valid-glyph #:resources resources))
           (width (canvas-width flat))
           (height (canvas-height flat)))
      (every (lambda (style)
               (let ((badge (mk-glyph (glyph-with-style style)
                                      #:resources resources)))
                 (and (< (abs (- (canvas-width badge) width)) 0.001)
                      (< (abs (- (canvas-height badge) height)) 0.001))))
             style-names)))

  (test-assert "every style renders an svg"
    (every (lambda (style)
             (string-contains (render-style style) "<svg"))
           style-names))

  (test-assert "an unknown style is reported with the valid names"
    (any (lambda (problem)
           (and (string-contains problem "unknown style 'glassy'")
                (string-contains problem "frosted-glass")))
         (validate-glyph (glyph-with-style 'glassy) #:resources resources)))

  (test-equal "a style written as a string is accepted"
    '()
    (validate-glyph (glyph-with-style "frosted glass") #:resources resources)))

;; ====== Gallery ======

(test-group "gallery"
  (test-equal "logo display names come from the logo title"
    "Sparkle"
    (logo-display-name 'sparkle #:resources resources))

  (test-equal "display names fall back to the file name"
    "rust"
    (logo-display-name 'rust #:resources resources))

  (let* ((groups (list (cons "test.scm" (list valid-glyph))))
         (html (gallery-html #:resources resources #:glyph-groups groups))
         (names (logo-names #:resources resources))
         (tiles (filter (lambda (line)
                          (string-contains line "class=\"tile\""))
                        (string-split html #\newline)))
         (badges (filter (lambda (line)
                           (string-contains line "class=\"badge-tile\""))
                         (string-split html #\newline))))
    (test-assert "every logo gets a tile"
      (= (length names) (length tiles)))
    (test-assert "every glyph gets a badge tile"
      (= 1 (length badges)))
    (test-assert "badge tiles show the glyph id"
      (and (string-contains html "(id . scheme-guile-test)")
           (string-contains html "<span class=\"name\">scheme-guile-test</span>")))
    (test-assert "badge tiles can be filtered by their text"
      (string-contains html "data-name=\"scheme-guile-test Scheme Guile\""))
    (test-assert "badge ids are namespaced by glyph group"
      (string-contains html "id=\"badge-testscm-scheme-guile-test\""))
    (test-assert "the gallery renders real badges, not just logos"
      (string-contains html ">Scheme<"))
    (test-assert "tiles show the glyph snippet"
      (string-contains html "(logo . sparkle)"))
    (test-assert "logo snippets can be copied"
      (string-contains html "data-copy=\"(logo . sparkle)\""))
    (test-assert "badge tiles copy a complete glyph definition"
      (and (string-contains html "data-copy=\"(define scheme-guile-test '((sections")
           (string-contains html "class=\"toast\" role=\"status\"")))
    (test-assert "the gallery script copies to the clipboard and shows a toast"
      (and (string-contains html "navigator.clipboard.writeText")
           (string-contains html "classList.add('show')")))
    (test-assert "logos are inlined instead of linked"
      (string-contains html "<svg"))
    (test-assert "logo ids are namespaced so they cannot clash"
      (and (string-contains html "id=\"logo-sparkle-sparkle-shine\"")
           (string-contains html "url(#logo-sparkle-sparkle-shine)")
           (not (string-contains html "url(#sparkle-shine)"))))
    (test-assert "the gallery shows the color palettes"
      (and (string-contains html "Color palettes")
           (string-contains html "class=\"palette\"")))
    (test-assert "every theme palette is shown"
      (every (lambda (theme)
               (string-contains html
                                (format #f ">~a <span class=\"meta\">"
                                        (symbol->string theme))))
             (theme-names)))
    (test-assert "every named color gets a swatch"
      (every (lambda (entry)
               (string-contains html
                                (format #f "data-copy=\"~a\"" (car entry))))
             named-colors))
    (test-assert "swatches carry their hex value"
      (and (string-contains html "data-copy=\"catppuccin-mocha-red\"")
           (string-contains html "background: #f38ba8")))
    (test-equal "the palette section has one swatch per color"
      (length named-colors)
      (count-substring "class=\"swatch\"" (palette-section)))
    (test-assert "the gallery links to the badge server documentation"
      (and (string-contains html "badge server documentation")
           (string-contains html "github.com/jjba23/ggg")))
    (test-assert "the gallery footer names the license, source and build"
      (and (string-contains html "MIT License")
           (string-contains html "api-docs/ggg")
           (string-contains html "id=\"build-sha\"")
           (string-contains html "class=\"site-footer\"")))
    (test-assert "the gallery shows the project mark"
      (string-contains html "ggg-main"))
    (test-assert "the gallery offers the same light theme toggle"
      (and (string-contains html "id=\"theme-toggle\"")
           (string-contains html "[data-theme=\"light\"]")
           (string-contains html "localStorage"))))

  (let ((groups ((@@ (ggg main) load-glyph-groups)
                 (string-append project-root "/glyphs")
                 #:resources resources)))
    (test-equal "glyph files are grouped by file name"
      '("jjba23.scm" "showcase.scm")
      (map car groups))
    (test-equal "every glyph of every file is in the gallery"
      (apply + (map (lambda (group)
                      (length ((@@ (ggg main) load-glyphs)
                               #:file (string-append project-root "/glyphs/"
                                                     (car group))
                               #:with-stdin? #f)))
                    groups))
      (apply + (map (lambda (group) (length (cdr group))) groups))))

  (let* ((path (format #f "~a/ggg-gallery-test-~a.html"
                       (temp-directory) (getpid)))
         (groups (list (cons "test.scm" (list valid-glyph))))
         (counts (call-with-values
                     (lambda ()
                       (write-gallery-page path
                                           #:resources resources
                                           #:glyph-groups groups))
                   list)))
    (test-equal "the gallery reports its badge and logo counts"
      (list 1 (length (logo-names #:resources resources)))
      counts)
    (test-assert "the gallery page is written to disk"
      (and (> (apply + counts) 0) (file-exists? path)))
    (test-assert "the written page is self contained"
      (string-contains (call-with-input-file path get-string-all) "<svg"))
    (test-assert "the gallery test writes inside the temporary directory"
      (string-prefix? (temp-directory) path))
    (delete-file path)))

;; ====== Showcase ======

(define (load-glyph-file name)
  "Load glyphs/NAME in a throw-away module, returning its ggg-glyphs."
  (save-module-excursion
   (lambda ()
     (load (string-append project-root "/glyphs/" name))))
  (get-setting 'ggg-glyphs))

(test-group "showcase"
  (let* ((main-glyphs (load-glyph-file "jjba23.scm"))
         (showcase-glyphs (load-glyph-file "showcase.scm"))
         (showcase-ids (map glyph-id showcase-glyphs))
         ;; The collection this file declares itself.  The `showcase-' twins are
         ;; the main set's declarations, rendered from the file it loads, so the
         ;; claims about the showcase's own look and layout stop at its badges.
         (own-glyphs (filter (lambda (glyph)
                               (not (string-prefix? "showcase-"
                                                    (glyph-id glyph))))
                             showcase-glyphs)))
    (test-assert "the showcase covers plenty of logos"
      (>= (length own-glyphs) 100))

    (test-assert "every showcase badge uses a logo"
      (every (lambda (glyph)
               (lookup (car (lookup glyph 'sections)) 'logo))
             own-glyphs))

    (test-equal "the showcase configuration is valid"
      '()
      (validate-glyphs showcase-glyphs #:resources resources))

    (test-assert "the jjba23 project badges are in the main glyph file"
      (every (lambda (id)
               (member id (map glyph-id main-glyphs)))
             '("byggsteg" "lucidplan" "maak" "bewaking"
               "hygguile" "veritas" "symbanta"
               "lang-python" "build-cmake" "test-jest"
               "db-postgresql" "ci-buildkite" "docs-markdown")))

    (test-assert "the whole main glyph file wears the crystal glass"
      ;; `crystal-mono' is the same glass with its labels set in a monospace
      ;; font, so a badge that asks for it is as crystal as the rest.
      (every (lambda (glyph)
               (memq (glyph-style glyph) '(crystal crystal-mono)))
             main-glyphs))

    (test-assert "the main glyph file keeps no old-looking badge of its own"
      (null? (filter (lambda (glyph)
                       (string-prefix? "showcase-" (glyph-id glyph)))
                     main-glyphs)))

    (test-assert "every badge of the main glyph file keeps its old shadow twin in the showcase"
      (let ((twins (filter (lambda (glyph)
                             (string-prefix? "showcase-" (glyph-id glyph)))
                           showcase-glyphs)))
        (and (>= (length twins) 50)
             ;; Every twin is a badge of its own, in the finish it declares.
             (every (lambda (glyph)
                      (eq? 'shadow (glyph-style glyph)))
                    twins)
             ;; ... and it twins a badge the main glyph file renders in glass.
             (every (lambda (glyph)
                      (member (substring (glyph-id glyph)
                                         (string-length "showcase-"))
                              (map glyph-id main-glyphs)))
                    twins)
             ;; The other way round too, so the two sets have no gap.
             (every (lambda (id)
                      (member (string-append "showcase-" id) showcase-ids))
                    (filter (lambda (id)
                              (not (string-prefix? "crystal-" id)))
                            (map glyph-id main-glyphs))))))

    (test-assert "showcase ids do not collide with the main glyph file"
      (null? (lset-intersection string=? (map glyph-id main-glyphs)
                                showcase-ids)))

    (test-assert "showcase ids are unique"
      (= (length showcase-ids) (length (delete-duplicates showcase-ids))))

    (test-assert "the showcase has one badge for every style"
      (every (lambda (style)
               (member (string-append "style-" (symbol->string style))
                       showcase-ids))
             style-names))

    (test-assert "showcase badges render"
      (string-contains (sxml->string* (mk-glyph (car showcase-glyphs)
                                                #:resources resources))
                       "<svg"))

    (test-equal "showcase badges color their accent section with catppuccin"
      'catppuccin-mocha-base
      (cdr (assq 'color
                 (cadr (lookup (car (filter (lambda (glyph)
                                              (string=? (glyph-id glyph)
                                                        "javascript"))
                                            showcase-glyphs))
                               'sections)))))

    ;; The `showcase-' twins are the one exception: they are the main set's own
    ;; declarations, which label themselves with the latte gray.
    (test-assert "every showcase badge of its own labels itself with catppuccin mocha"
      (every (lambda (glyph)
               (let ((label (car (lookup glyph 'sections))))
                 (every (lambda (key)
                          (let ((name (lookup label key)))
                            (and (symbol? name)
                                 (string-prefix? "catppuccin-mocha-"
                                                 (symbol->string name)))))
                        '(background color))))
             own-glyphs))

    (test-assert "every showcase accent is a real theme color"
      (every (lambda (glyph)
               (let ((accent (cadr (lookup glyph 'sections))))
                 (every (lambda (key)
                          (not (color-error (lookup accent key))))
                        '(background color))))
             own-glyphs))

    (test-assert "the showcase second sections mix the theme families"
      (let* ((accent-name (lambda (glyph)
                            (symbol->string
                             (lookup (cadr (lookup glyph 'sections)) 'background))))
             (families (delete-duplicates
                        (filter identity
                                (map (lambda (name)
                                       (find (lambda (family)
                                               (string-prefix? family name))
                                             '("catppuccin-" "doom-" "dracula-"
                                               "solarized-" "modus-")))
                                     (map accent-name own-glyphs))))))
        (equal? (sort families string<?)
                '("catppuccin-" "doom-" "dracula-" "modus-" "solarized-"))))

    (test-assert "every theme has a variant badge"
      (let ((accents (map (lambda (glyph)
                            (lookup (cadr (lookup glyph 'sections)) 'background))
                          own-glyphs)))
        (every (lambda (accent) (member accent accents))
               '(catppuccin-mocha-mauve
                 catppuccin-macchiato-teal
                 catppuccin-frappe-peach
                 catppuccin-latte-mauve
                 doom-one-blue
                 doom-one-light-magenta
                 dracula-purple
                 dracula-alucard-pink
                 solarized-dark-cyan
                 solarized-light-yellow
                 modus-operandi-red
                 modus-vivendi-green))))))

;; ====== Contrast ======

(test-group "contrast"
  (define minimum-contrast 4.5)

  (define (color-components color)
    "The (red green blue) bytes of COLOR, a #rgb, #rgba, #rrggbb or #rrggbbaa
string."
    (let* ((digits (substring color 1))
           (digits (case (string-length digits)
                     ((3) (list->string
                           (append-map (lambda (character)
                                         (list character character))
                                       (string->list digits))))
                     ((4) (list->string
                           (append-map (lambda (character)
                                         (list character character))
                                       (string->list (substring digits 0 3)))))
                     ((6) digits)
                     ((8) (substring digits 0 6))
                     (else digits))))
      (list (string->number (substring digits 0 2) 16)
            (string->number (substring digits 2 4) 16)
            (string->number (substring digits 4 6) 16))))

  (define (linear-channel value)
    (let ((channel (/ value 255.0)))
      (if (<= channel 0.03928)
          (/ channel 12.92)
          (expt (/ (+ channel 0.055) 1.055) 2.4))))

  (define (relative-luminance color)
    (let ((components (color-components color)))
      (+ (* 0.2126 (linear-channel (list-ref components 0)))
         (* 0.7152 (linear-channel (list-ref components 1)))
         (* 0.0722 (linear-channel (list-ref components 2))))))

  (define (contrast-ratio one two)
    (let* ((a (relative-luminance one))
           (b (relative-luminance two)))
      (/ (+ (max a b) 0.05) (+ (min a b) 0.05))))

  (define (failing-sections glyph)
    (let ((sections (lookup glyph 'sections)))
      (filter-map
       (lambda (section index)
         (let* ((background (resolve-color (lookup section 'background)))
                (ink (resolve-color (lookup section 'color)))
                (ratio (contrast-ratio background ink)))
           (and (< ratio minimum-contrast)
                (format #f "~a section ~a: ~a on ~a is ~,2f:1"
                        (glyph-id glyph) index
                        (lookup section 'color)
                        (lookup section 'background)
                        ratio))))
       sections
       (iota (length sections) 1))))

  (test-equal "every glyph section reaches at least 4.5:1 contrast"
    '()
    (append-map failing-sections
                (append (load-glyph-file "jjba23.scm")
                        (load-glyph-file "showcase.scm")))))

;; ====== Destination directory ======

(test-group "destination"
  (let* ((dir (string-append (temp-directory) "/ggg-keep-test"))
         (kept (string-append dir "/kept.svg"))
         (prepare (@@ (ggg main) prepare-destination)))
    (ensure-directory dir)
    (call-with-output-file kept
      (lambda (port) (display "kept" port)))

    (with-output-to-string (lambda () (prepare dir #:keep? #t)))
    (test-assert "--keep leaves existing files alone"
      (file-exists? kept))

    (with-output-to-string (lambda () (prepare dir)))
    (test-assert "the destination is cleared by default"
      (and (file-exists? dir)
           (not (file-exists? kept))))

    (delete-directory-tree dir)))

;; ====== The command line ======
;;
;; `scripts/ggg' is the launcher an installed copy runs: it parses the flags
;; with `getopt' before handing them to the Scheme program, so a flag the
;; program accepts and the launcher does not is a flag an installed copy cannot
;; use -- which is what happened to `--list-styles'.  Read both and compare.

(define (file-text path)
  "The whole of PATH as a string."
  (call-with-input-file path get-string-all))

(define (launcher-options)
  "The long options the launcher's getopt accepts."
  (let* ((text (file-text (string-append project-root "/scripts/ggg")))
         (match (string-match "--long ([^ ]+) --" text)))
    (map (lambda (option)
           (string->symbol (string-trim-right option #\:)))
         (string-split (match:substring match 1) #\,))))

(define (program-options)
  "The long options main.scm's option-spec declares."
  (let* ((text (file-text (string-append project-root "/src/ggg/main.scm")))
         (start (string-contains text "(option-spec"))
         (end (string-contains text "(options (catch")))
    (if (and start end (< start end))
        (map (lambda (match)
               (string->symbol (match:substring match 1)))
             (list-matches "\\(([a-z][a-z-]+) \\("
                           (substring text start end)))
        '())))

(test-group "command line"
  (test-assert "the launcher and the program both declare options"
    (and (>= (length (launcher-options)) 10)
         (>= (length (program-options)) 10)))

  (test-equal "the launcher passes every option the program accepts"
    ;; --resources is the launcher's own: it passes the resources directory the
    ;; installation carries, so it is not a flag a user types.
    '(resources)
    (lset-difference eq? (program-options) (launcher-options)))

  (test-equal "the launcher offers no option the program would refuse"
    '()
    (lset-difference eq? (launcher-options) (program-options))))

;; ====== Web server ======

(test-group "server"
  (define* (badge-request target #:optional (method 'GET))
    (let ((question (string-index target #\?)))
      (build-request (build-uri 'http #:host "localhost"
                                #:port 80
                                #:path (if question
                                           (substring target 0 question)
                                           target)
                                #:query (and question
                                             (substring target (1+ question))))
                     #:method method
                     #:port 80)))

  (define* (fetch path #:optional (method 'GET))
    "The response and body for PATH, as a (response body) list."
    (call-with-values
        (lambda ()
          (badge-handler (badge-request path method) ""
                         #:resources resources))
      list))

  (test-equal "query strings are percent-decoded into name/value pairs"
    '(("label" . "ci build") ("text" . "passing"))
    (query-params "label=ci%20build&text=passing"))

  (test-assert "a request describes a two-section badge"
    (let ((glyph (badge-glyph (query-params "label=ci&text=passing"))))
      (equal? '("ci" "passing")
              (map (lambda (section) (lookup section 'text))
                   (lookup glyph 'sections)))))

  (test-equal "the logo decorates the first section"
    "guix"
    (lookup (car (lookup (badge-glyph (query-params "label=ci&text=passing&logo=guix"))
                         'sections))
            'logo))

  (test-equal "a badge without a label has a single section"
    1
    (length (lookup (badge-glyph (query-params "text=passing")) 'sections)))

  (test-equal "theme color names and hex colors both work"
    '(catppuccin-mocha-green "#111111")
    (let ((section (car (lookup (badge-glyph (query-params "text=x&bg=catppuccin-mocha-green&fg=%23111111"))
                                'sections))))
      (list (lookup section 'background) (lookup section 'color))))

  (test-equal "the label and every text parameter become sections"
    '("start" "one" "two" "three")
    (map (lambda (section) (lookup section 'text))
         (lookup (badge-glyph (query-params "label=start&text=one&text=two&text=three"))
                 'sections)))

  (test-equal "the Nth bg and fg belong to the Nth text section"
    '((catppuccin-mocha-green catppuccin-mocha-base)
      (catppuccin-mocha-red catppuccin-mocha-text))
    (map (lambda (section)
           (list (lookup section 'background) (lookup section 'color)))
         (lookup (badge-glyph (query-params "text=one&text=two&bg=catppuccin-mocha-green&bg=catppuccin-mocha-red&fg=catppuccin-mocha-base"))
                 'sections)))

  (test-assert "a valid request answers with an SVG badge"
    (let* ((result (fetch "/badge.svg?text=passing&bg=catppuccin-mocha-green"))
           (response (car result))
           (body (cadr result)))
      (and (= 200 (response-code response))
           (equal? '(image/svg+xml)
                   (assoc-ref (response-headers response) 'content-type))
           (string-contains body "<svg")
           (string-contains body ">passing<"))))

  (test-assert "the root path serves the badge builder"
    (let* ((result (fetch "/"))
           (response (car result))
           (body (cadr result)))
      (and (= 200 (response-code response))
           (equal? '(text/html)
                   (assoc-ref (response-headers response) 'content-type))
           (string-contains body "id=\"preview\"")
           (string-contains body "id=\"sections\"")
           (string-contains body "catppuccin-mocha-green")
           (string-contains body "data-style=\"neon\""))))

  (test-assert "a URL in crystal glass answers with the glass"
    (let* ((result (fetch "/badge.svg?label=glass&text=crystal&style=crystal"))
           (response (car result))
           (body (cadr result)))
      (and (= 200 (response-code response))
           (string-contains body "url(#ggg-badge-frost)")
           (string-contains body "url(#ggg-badge-warm)")
           (string-contains body "-apple-system"))))

  (test-assert "a URL in crystal glass can ask for the monospace labels"
    (let ((body (cadr (fetch "/badge.svg?text=crystal&style=crystal-mono"))))
      (and (string-contains body "ui-monospace")
           (string-contains body "url(#ggg-badge-frost)"))))

  (test-assert "the builder offers every badge style as a card"
    (let ((body (cadr (fetch "/"))))
      (every (lambda (style)
               (string-contains body (format #f "data-style=\"~a\"" style)))
             style-names)))

  (test-assert "the builder offers a crystal starting point"
    (let ((body (cadr (fetch "/"))))
      (and (string-contains body "data-preset=\"6\"")
           (string-contains body "Crystal glass")
           (string-contains body "style: 'crystal'")
           (string-contains body "style: 'crystal-mono'"))))

  (test-assert "the builder autocompletes every named color"
    (let ((body (cadr (fetch "/"))))
      (every (lambda (entry)
               (string-contains body (format #f "\"~a\"" (car entry))))
             named-colors)))

  (test-assert "the builder footer names the license, source, docs and build"
    (let ((body (cadr (fetch "/"))))
      (and (string-contains body "MIT License")
           (string-contains body "github.com/jjba23/ggg")
           (string-contains body "api-docs/ggg")
           (string-contains body "ggg/dist/gallery.html")
           (string-contains body "id=\"build-sha\"")
           (string-contains body "src=\"/logo.svg\"")
           (string-contains body "Browse the gallery"))))

  (test-assert "the builder offers a light theme"
    (let ((body (cadr (fetch "/"))))
      (and (string-contains body "id=\"theme-toggle\"")
           (string-contains body "[data-theme=\"light\"]")
           (string-contains body "localStorage"))))

  (test-assert "the logo endpoint serves a logo document"
    (let* ((result (fetch "/logo.svg?name=guix"))
           (response (car result))
           (body (cadr result)))
      (and (= 200 (response-code response))
           (equal? '(image/svg+xml)
                   (assoc-ref (response-headers response) 'content-type))
           (string-contains body "<svg"))))

  (test-assert "an unknown logo is a 404 from the logo endpoint"
    (= 404 (response-code (car (fetch "/logo.svg?name=no-such-logo")))))

  (test-assert "a logo name that is a path is refused"
    (= 400 (response-code
            (car (fetch "/logo.svg?name=..%2F..%2Fetc%2Fpasswd")))))

  (test-assert "the project logo is served without a name"
    (let* ((result (fetch "/logo.svg"))
           (response (car result))
           (body (cadr result)))
      (and (= 200 (response-code response))
           (equal? '(image/svg+xml)
                   (assoc-ref (response-headers response) 'content-type))
           (string-contains body "ggg-main"))))

  (test-assert "an unknown path is a 404"
    (= 404 (response-code (car (fetch "/nope")))))

  (test-assert "only GET is served"
    (= 405 (response-code (car (fetch "/badge.svg?text=x" 'POST)))))

  (test-assert "a missing text parameter is a 400 that names it"
    (let* ((result (fetch "/badge.svg"))
           (response (car result))
           (body (cadr result)))
      (and (= 400 (response-code response))
           (string-contains body "text"))))

  (test-assert "an unknown color is a 400 that names it"
    (let* ((result (fetch "/badge.svg?text=x&bg=catppuccin-mocha-nope"))
           (response (car result))
           (body (cadr result)))
      (and (= 400 (response-code response))
           (string-contains body "catppuccin-mocha-nope"))))

  (test-assert "an unknown logo is a 400"
    (= 400 (response-code (car (fetch "/badge.svg?text=x&logo=no-such-logo")))))

  (test-assert "text that looks like markup is escaped, not injected"
    (let ((body (cadr (fetch "/badge.svg?text=%3Cscript%3E"))))
      (and (string-contains body "&lt;script&gt;")
           (not (string-contains body "<script>")))))

  (test-assert "an overlong text is refused"
    (= 400
       (response-code
        (car (fetch (format #f "/badge.svg?text=~a"
                            (make-string 101 #\a)))))))

  (test-assert "an empty text section is refused"
    (= 400 (response-code (car (fetch "/badge.svg?text=one&text=")))))

  (test-assert "more than ten sections is refused"
    (= 400
       (response-code
        (car (fetch (format #f "/badge.svg?~a"
                            (string-join (map (lambda (index) "text=x")
                                              (iota 11))
                                         "&"))))))))

(test-end "ggg")

(let ((passed (test-runner-pass-count runner))
      (failed (test-runner-fail-count runner))
      (skipped (test-runner-skip-count runner)))
  (display (format #f "\n~a checks: ~a passed, ~a failed, ~a skipped\n"
                   (+ passed failed skipped) passed failed skipped))
  (exit (if (zero? failed) 0 1)))
