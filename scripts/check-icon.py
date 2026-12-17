"""Check the actual macOS icon variants in the packaged application."""
import json
import pathlib
import plistlib
import subprocess
import sys

contents = pathlib.Path(sys.argv[1]) / 'Contents'
resources = contents / 'Resources'
info = plistlib.loads((contents / 'Info.plist').read_bytes())
assert info.get('CFBundleIconName') == 'AppIcon'
assert 'CFBundleIconFile' not in info and not list(resources.glob('*.icns'))
assets = json.loads(subprocess.check_output(
    ['xcrun', 'assetutil', '--info', str(resources / 'Assets.car')]))
for appearance, art in [('Aqua', 'AboutLight'), ('DarkAqua', 'AboutDark')]:
    variant = [item for item in assets if item.get('Appearance') == 'NSAppearanceName' + appearance]
    assert any(item.get('AssetType') == 'IconImageStack' and item.get('Name') == 'AppIcon'
               for item in variant), appearance
    visible = {layer['Name'] for item in variant if item.get('Name') == 'AppIcon/Group'
               for layer in item['Layers'] if layer.get('LayerOpacity', 1) > 0}
    assert visible == {'AppIcon_Assets/' + art}, visible
    print('Icon verified', appearance, art)
