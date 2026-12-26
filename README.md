# MSFS 2024 Highlight Toggle

A PowerShell console utility for turning off blue cockpit highlights in Microsoft Flight Simulator 2024. Created with the help of OpenAI Codex and tested on my own installation.

## What it changes

- **Standard MSFS controls:** toggles the highlight marker in `Interactions.xml`. A `.bak` file records the state immediately before each change.
- **PMDG 737-600 through -900:** toggles the captain’s yoke highlight on detected compatible packages. The patch also disables grabbing that yoke with a VR controller. Physical joystick input remains available.
- **iniBuilds A350 (package version 2.0.0 only):** toggles cockpit control highlights and retains the original cockpit behavior file for restoration. The ON → OFF → ON cycle was verified against the original file hash on my installation.

## Getting started

1. Download `Toggle-MSFS2024-BlueHighlight.ps1` from the latest release.
2. Open it in a text editor and set `$Community` to your MSFS 2024 Community folder. Set `$XmlPath` to your installation’s `Interactions.xml` if needed.
3. Close MSFS. Run the script from an interactive Windows PowerShell 5.1 or newer console:

   ```powershell
   .\Toggle-MSFS2024-BlueHighlight.ps1
   ```

4. Use **Up/Down** to select a row and **Space** to change its state immediately. **R** refreshes, **H** opens help, and **Q** quits. Restart MSFS to see the change.

Green **BLUE HIGHLIGHT OFF** means the patch is active. **BLUE HIGHLIGHT ON** means the original setting is in place. Quick operations may finish before the spinner visibly rotates.

MSFS or aircraft updates can overwrite modified files. The utility is independent of Microsoft, PMDG, and iniBuilds.

## License

[MIT](LICENSE). The release contains the utility only.
