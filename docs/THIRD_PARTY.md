# Upstream provenance

- ClashX v1.140.0: https://github.com/ClashX-Pro/ClashX/tree/1.140.0 — the source archive supplied by the user is the basis of this fork. AGPL-3.0; retain original notices and LICENSE.
- Clash Verge Rev v2.6.0: https://github.com/clash-verge-rev/clash-verge-rev/tree/v2.6.0 — GPL-3.0; reviewed configuration and release behavior, not copied Rust or Tauri implementation. The original source archive supplied by the user is not redistributed here.
- Mihomo v1.19.35: https://github.com/MetaCubeX/mihomo/tree/v1.19.35 — standalone executable extracted from the pinned Clash Verge Rev macOS archive; source and license upstream. The retained auxiliary bridge uses Mihomo v1.19.24.
- GeoIP database: https://github.com/MetaCubeX/meta-rules-dat/releases/tag/latest — build-time asset from upstream; check source database notices before public redistribution.
- Other Swift/Go dependencies remain in Podfile and go.mod/go.sum. Public distribution must include applicable notices and corresponding source/build instructions, and verify trademark/name and code-signing requirements. This is a development preview, not an official release from any upstream.

## Release checklist

The two blue cloud images are supplied artwork. No independent evidence of redistribution rights is included. Confirm permission or replace them before publishing. Check the app icon catalog, AboutLight.png, AboutDark.png and menu_icon@2x.png as well as the screenshots. Review app/ClashX/Vendor and each dependency listed in scripts/specs and go.mod. Retain notices and provide corresponding source for distributed builds where applicable.
