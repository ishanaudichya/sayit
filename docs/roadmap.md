# Voice keyboard roadmap

Hold Fn, speak, release, and keep working in the text field you already had open. A browser search, an AI prompt, a message, and a document should all feel like the same interaction. The keyboard has no account, service dependency during dictation, or subscription. Apple may need to install speech assets before the first offline session.

## 1. Identity and first pass

- Pick a searchable name that fits system-wide input. Check the exact name against related apps, repositories, and domains before publishing.
- Use the macOS sidebar, native Liquid Glass controls, and a shared graphite and periwinkle palette. Keep the glass treatments around the main controls and the recording overlay so text stays legible.
- Lead the main window with trying dictation and managing its dictionary. Make listening, preparing, success, and failure legible in the overlay without taking focus.
- Keep the short success cue independent from readiness for the next shortcut press.

### Logo

The shared [mark](../site/mark.png) was generated with the built-in ImageGen tool. The icon generator uses it to draw the macOS icon.

```text
Use case: logo-brand. Create one original symbol for a premium dark-first macOS voice keyboard. Design a distinctive nearly square silhouette from two thick folded parallel strokes that converge toward a narrow vertical cursor-shaped slit, with a tiny detached terminal dot only if it improves balance. Convey voice becoming a keystroke with negative space and a compact, confident silhouette. Art direction: precision-machined pale periwinkle, between a flat glyph and lightly frosted ceramic, with one restrained cool edge highlight and no bloom. The mark must read at 24 pixels. Center it, straight-on, and keep generous transparent padding. Isolated transparent background. No text, letters, microphone, speech bubble, standalone waveform bars, mockup, framing tile, or watermark.
```

### Website artwork

The [optical-glass backdrop](../site/optical-glass.jpg) was generated with the built-in ImageGen tool and exported as a JPEG for the site.

```text
Use case: ads-marketing. Create a widescreen abstract photographic backdrop for a dark macOS voice utility website. An extreme close-up studio photograph of a single machined optical-glass wedge with a rounded polished edge, seen diagonally across the lower right of a very dark midnight-blue field. Cobalt and periwinkle light only travels along the visible edge and through the thickness of that one piece. Tactile smoked glass, precise refractions, crisp thin highlight at the edge, velvet shadows. Leave the whole left half and upper edge very dark and visually quiet for white typography. The glass wedge should be broad enough to disappear partially outside the bottom and right edges. Art direction similar to high-end industrial product photography, composed and minimal. No text, logo, stars, swirls, particles, multiple floating objects, rainbow colors, illustration, or UI.
```

### Social preview

The [repository cover](../site/social-preview.jpg) uses the built-in ImageGen tool and the existing SaeIt mark.

```text
Use case: text-localization. Edit the existing GitHub social cover. Change only the large left wordmark to the exact five lowercase letters “saeit” (s, a, e, i, t). The fourth letter must be a short lowercase i with an unmistakable detached round dot above its stem. Use the same strong off-white sans-serif type and optical balance as the source. Preserve the tagline exactly as “On-device dictation for macOS”, the periwinkle symbol on the right, its lighting, the dark background, framing, and the 2:1 landscape aspect ratio. No other edits.
```

## 2. Make the keyboard feel immediate

- The `Dictation` signpost category records shortcut press, microphone readiness, first partial transcript, release, final text, and paste event without recording the text. Use Instruments to record cold and warm p50/p95 timings with formatting on and off.
- Setup now checks the microphone, Accessibility, and Apple's supported speech locale and assets. Measure first-word capture and the effect of preparing the analyzer before a press. Make slow formatting fall back to usable text within a measured budget.
- Check rapid repeat, short search queries, interrupted audio, secure fields, focus changes, and clipboard updates. Keep completed text recoverable when it cannot be inserted.
- Verify a full session with network access disabled after setup in a browser, a chat client, a prompt field, and an editor. Include an external keyboard, a full-screen app, and VoiceOver in the native pass.

## 3. Improve everyday dictation

- Validate preferred spellings on the recognition path independently of optional cleanup. Make it easy to add a correction from history and preview a spoken shortcut.
- Add configurable shortcuts and a clear hands-free mode. Keep search input literal and preserve punctuation or line breaks where the destination needs them.
- Explore saving a dictation as a note after the voice keyboard passes its release checks.

## 4. Ship the portfolio release

- Include a real screen recording showing Fn-to-insertion across apps, a custom vocabulary example, and a network-disabled take. Keep the interactive browser simulation as a quick introduction.
- Add a repeatable CI build, focused tests for session transitions and dictionary rules, and an architecture overview explaining the Swift concurrency and AppKit integration.
- Produce a signed and notarized direct download once a Developer ID is available. Link the actual release from the site and README after the installation flow is verified on a clean Mac.
