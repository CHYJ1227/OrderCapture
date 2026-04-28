#!/bin/bash
set -e

# Ensure dist directory exists
mkdir -p dist

# Remove existing app
rm -rf dist/OrderCapture.app

# Create bundle structure
mkdir -p dist/OrderCapture.app/Contents/MacOS
mkdir -p dist/OrderCapture.app/Contents/Resources

# Copy executable
if [ -f .build/release/OrderCapture ]; then
    cp .build/release/OrderCapture dist/OrderCapture.app/Contents/MacOS/
else
    echo "Error: Executable not found at .build/release/OrderCapture"
    exit 1
fi

# Copy icon
if [ -f AppIcon.icns ]; then
    cp AppIcon.icns dist/OrderCapture.app/Contents/Resources/
else
    echo "Warning: AppIcon.icns not found"
fi

# Create Info.plist
cat > dist/OrderCapture.app/Contents/Info.plist <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>OrderCapture</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.ordercapture.app</string>
    <key>CFBundleDisplayName</key>
    <string>订单截图</string>
    <key>CFBundleName</key>
    <string>OrderCapture</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

# Ad-hoc code signing (Required for Notifications and Automation)
xattr -cr dist/OrderCapture.app
codesign --force --deep --sign - dist/OrderCapture.app

echo "Packaging complete: dist/OrderCapture.app"
