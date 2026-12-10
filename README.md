# Tarantula

A web browser for Ubuntu Touch 24.04, built for one-handed use. The address bar and buttons sit at the bottom
of the screen, within reach of your thumb, and the bar tucks away while you scroll.

Tarantula uses Qt 6 WebEngine, the same engine as the stock browser, so websites behave the same. What it changes
is everything around the page.

## Features

- Address bar at the bottom: shows the site's name while you read, the full address when you edit,
  and suggestions from your bookmarks and history as you type.
- Tabs and private tabs. Private tabs keep no history, and their cookies are cleared when the last one closes.
- Bookmarks and history (kept for 90 days), with search.
- Downloads: open a file or share it with another app through Content Hub.
- Ad and tracker blocking with EasyList and EasyPrivacy, updated weekly, with a per-site switch.
- Desktop site per site, dark pages, find in page, fullscreen video.
- Sites ask before using your camera, microphone, location or notifications.
- Opens links from other apps when set as the default browser.

## Install

From the [OpenStore](https://open-store.io/app/tarantula.fogos) on an Ubuntu Touch 24.04 device (arm64).

## Build

On arm64 Ubuntu 24.04 (an Ubuntu Touch device's chroot or container, an arm64 board or VM):

```
./build.sh
```

This builds the QML runner in `runner/`, fetches the filter lists for the first start and writes
`tarantula.fogos_<version>_arm64.click`.

## Privacy

Tarantula sends nothing about you anywhere. Apart from the pages you open, it only downloads the EasyList and
EasyPrivacy filter lists once a week. Search suggestions are off by default; when you turn them on, what you
type in the address bar goes to your search engine.

## Contact

Bugs and ideas: open an issue here, or write to tarantula@vijaiaeroastro.com.

## License

Tarantula is free software under the GNU General Public License, version 3 (see `LICENSE`).

The bundled filter lists come from [EasyList](https://easylist.to) (EasyList and EasyPrivacy, © The EasyList
authors), used under the GNU General Public License, version 3.
