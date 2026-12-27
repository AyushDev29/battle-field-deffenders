# Browser release for friends

This project keeps Forward+ for desktop and uses Godot's Compatibility renderer for WebGL 2 browser exports.

## 1. Install the matching export templates

Open `fieldwork-main/project.godot` in Godot 4.8. In Godot, open **Editor → Manage Export Templates** and install the **4.8.stable** templates. The web exporter needs its matching templates before it can create a browser build.

## 2. Set up the Web export preset

1. Open **Project → Export**.
2. Click **Add…**, then select **Web**.
3. Name the preset `Friends Web Release`.
4. Leave **Thread Support** and **Extensions Support** off for the simplest hosting setup.
5. Turn **Export With Debug** off in the save dialog. This makes the release export instead of a debug build.
6. Click **Export Project** and save as `build/web/index.html`. If asked to overwrite the existing file, choose **OK**.

Godot creates several companion files beside `index.html`. Keep those files together and keep their exported names unchanged. Web exports use WebGL 2 and the Compatibility renderer. Single-threaded exports avoid the extra cross-origin isolation headers required by threaded exports. See the [Godot Web export guide](https://docs.godotengine.org/en/4.8/tutorials/export/exporting_for_web.html).

## 3. Test the exported release

Use Godot's **Run in Browser** button if it appears after the templates are installed. Test in current Chrome or Edge on desktop. Check that the base screen fits, mouse capture and fullscreen work after a click, audio starts after input, and the first raid can be played. Open the browser developer console with **F12** and check for WebGL, resource, or script errors.

Do not open `index.html` directly from File Explorer. Browsers block the game files when launched from a `file://` address. Use the local preview server in `RUN_WEB_PREVIEW.bat`, or upload the package to itch.io and test the hosted page.

The browser build may run slower than the desktop build. Play through several waves and check controls, fullscreen, sound, and performance before sharing it. Keep the Godot editor open only while exporting; friends do not need Godot installed.

## 4. Package and share with friends on itch.io

1. Zip the **contents** of `build/web`, so `index.html` is at the root of the ZIP. Include all files (`index.html`, `.js`, `.wasm`, `.pck`, and icons). Do not zip the `web` folder itself.
2. Create an itch.io project and choose **HTML Game**.
3. Upload the ZIP and mark it as playable in the browser.
4. Keep the project in draft while checking the page. For a friends-only feedback round, use itch.io's **Unlisted in search & browse** visibility and send the link directly. The game is browser-playable from its itch.io page; friends do not need to download Godot.

This project is not uploaded or published automatically. You need to sign in to itch.io, create the project, upload the ZIP, and choose its visibility.

See itch.io's guides for [uploading HTML games](https://itch.io/docs/creators/html5) and [access control](https://itch.io/docs/creators/access-control).
