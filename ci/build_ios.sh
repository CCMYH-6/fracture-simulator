#!/bin/bash
set -euo pipefail
GODOT_VERSION="4.8-stable"

python3 -m pip install --quiet --break-system-packages pillow
python3 tools/gen_textures.py

curl -fLO "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}/Godot_v${GODOT_VERSION}_macos.arm64.zip"
unzip -q "Godot_v${GODOT_VERSION}_macos.arm64.zip"

curl -fLO "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}/Godot_v${GODOT_VERSION}_export_templates.tpz"
mkdir -p "$HOME/Library/Application Support/Godot/export_templates/4.8.stable"
unzip -q "Godot_v${GODOT_VERSION}_export_templates.tpz" -d templates_tmp
cp -R templates_tmp/templates/* "$HOME/Library/Application Support/Godot/export_templates/4.8.stable/"

GODOT=$(find . -maxdepth 5 -name "Godot" -type f | head -1)
echo "Godot binary: $GODOT"
chmod +x "$GODOT"
"$GODOT" --headless --import --path . || true

mkdir -p build/ios
"$GODOT" --headless --path . --export-release "iOS" "build/ios/FractureSimulator.xcodeproj"
ls -la build/ios

cd build/ios
XCPROJ=$(ls -d *.xcodeproj | head -1)
SCHEME=$(xcodebuild -list -project "$XCPROJ" | awk '/Schemes:/{flag=1;next} flag && NF {print $1; exit}')
echo "Project=$XCPROJ Scheme=$SCHEME"
xcodebuild -project "$XCPROJ" -scheme "$SCHEME" \
  -configuration Release -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath DerivedData \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="" PROVISIONING_PROFILE_SPECIFIER="" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
  build
cd ../..

APP=$(find build/ios/DerivedData -name "*.app" -maxdepth 6 | head -1)
echo "App: $APP"
mkdir -p Payload
cp -R "$APP" Payload/
zip -qry FractureSimulator-unsigned.ipa Payload
ls -lh FractureSimulator-unsigned.ipa
