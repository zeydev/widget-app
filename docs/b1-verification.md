# Sill Track B1 verification

## Simulator

The App jobs in GitHub Actions run XCUITest and export whole-screen PNGs under
`Screenshots/` in the per-variant `sill-ui-test-results-main`,
`sill-ui-test-results-dark`, and `sill-ui-test-results-accessibility` artifacts.
The tests use their own
database and launch without an App Group. The new-widget flow can run without
an account or network. Chat uses deterministic, bundled sample designs.

The [Sill iOS canvas](https://doop.design/c/l_xc-4PGWx) Screens page is the visual
reference. Use the empty Library, picker, chat states, Home Screen previews,
saved sheet, guide, and detail as the matching references.

Intentional differences include native sheet and alert styling, a compose
field with a send button, and an illustration that uses SF Symbols instead
of Apple app icon artwork. An individual size choice produces one layout.
Choose All three to switch between sizes in preview. Editing opens in chat
with the existing design at the top.

## TestFlight checks still to run on an iPhone

1. Install the signed app, create and save one widget in All three sizes, and
   save a second design in just one size. Confirm both appear in the Library.
2. Touch and hold the Home Screen, enter widget editing, search for Sill and
   add a widget. Repeat for each Sill size. In each installed widget, touch and
   hold, tap Edit Widget and verify the Design picker lists the matching
   designs. Select one, and compare the real widget with the app preview in
   light and dark appearance.
3. Edit and save a placed widget from chat. Confirm the same placed widget
   picks up the change. Record the build number, iOS version, and elapsed
   refresh time. Repeat after terminating and relaunching Sill.
4. Delete a placed design. Confirm the picker drops it and the installed slot
   shows the removed-design state after WidgetKit reloads.

See [TestFlight setup](setup/testflight.md) for the signed build workflow.
