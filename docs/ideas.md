# Ideas for Vermiculate

This document collects ideas for making Vermiculate more useful as a small, focused pattern generator. The goal is to improve exploration and repeatability without turning it into a general-purpose halftoning or image-processing application.

## Presets

Presets should be named combinations of the settings that define a pattern. They should be starting points, not fixed artworks.

Possible first presets:

- **Fine** — small spacing and a restrained amount of black for detailed prints.
- **Bold** — wider spacing and thicker forms for posters and large formats.
- **Labyrinth** — dense, continuous shapes with a maze-like appearance.
- **Quiet** — a lighter pattern with more white space.
- **Tile** — settings prepared for a seamless repeating pattern.
- **A2 poster** — a practical starting point for an A2 print.

Each preset could store:

- spacing;
- black proportion;
- tileable mode;
- inversion and white background;
- export format and resolution;
- optionally, a default paper size.

The seed should remain separate from the preset. A preset describes the style; the seed describes the particular drawing.

## Series of patterns

A series would generate several related patterns instead of one random result. This could make the app more useful for posters, print editions, textile tests and visual research.

Possible ways to create a series:

1. Keep the settings fixed and generate several seeds.
2. Keep the seed fixed and vary the black proportion.
3. Keep the seed fixed and vary the spacing within a chosen range.
4. Generate a controlled progression from light to dark.
5. Generate a set of tileable patterns with the same dimensions.

The user should be able to choose the number of variations and the output folder. Files could be named with the dimensions, spacing, black proportion and seed so that every result remains identifiable.

## Series sheet and comparison view

Before exporting individual files, Vermiculate could display a contact sheet of the generated variations. This would make it easier to compare a series and select the most interesting result.

Useful controls could include:

- number of columns;
- number of variations;
- whether to vary the seed, spacing or black proportion;
- a button to save the whole sheet as a PDF or PNG;
- a button to export only the selected patterns.

## Reproducibility

The seed is already part of the core generator. It could become more visible in the app:

- show the full seed in an information panel;
- copy the seed from the preview;
- reopen a pattern from its seed and settings;
- include the full seed in an optional sidecar JSON file;
- offer a small “Copy recipe” action for sharing a pattern.

The current filename includes only the last four digits of the seed. That is convenient to read, but it is not enough to reproduce a pattern by itself.

## Preset and series workflow

A simple workflow could be:

1. Choose a preset.
2. Generate or enter a seed.
3. Explore one pattern in the main preview.
4. Generate a small series of related variations.
5. Compare them in a contact sheet.
6. Export the selected SVG, PDF or PNG files.

## Possible later features

- Save and rename personal presets.
- Mark patterns as favourites.
- Keep a small local history of recent seeds.
- Export a PDF contact sheet with the settings printed below each pattern.
- Generate a multi-page PDF containing a complete series.
- Add a “lock pattern, change threshold” mode for exploring different black proportions without rerunning the simulation.
- Add a small preview of the 2 × 2 tile next to the main page preview.

## Connectable tiles (for the end)

A set of 12 variations whose edges are compatible, so that each piece can be rotated by 90°, 180° or 270° and placed next to any other piece to build a larger composition.

This is not the same thing as the current repeatable mode. A repeatable tile only makes its own opposite edges match. For free assembly, every edge of every piece has to share the same edge profile:

- all four edges of all twelve pieces use one common border strip, so that any edge meets any other edge;
- the profile must read the same in both directions, because a neighbouring piece meets an edge reversed;
- the four corners must agree with each other;
- the interior of each piece is simulated against that shared border, with a different seed per piece.

This needs a new way to generate the pattern, not a new setting. A first step could be to test it on a single square piece rotated four times. The export would be twelve numbered pieces at the same size, with a preview of a freely assembled arrangement.

## Scope

The main strength of Vermiculate is its narrow focus: generate an original procedural pattern and export it cleanly for print. Image halftoning, photo processing, colour separation and a large collection of unrelated algorithms should remain outside the initial scope.
