# Messenger Transport Logger

This is a minimal iOS app that uses the official Genesys mobile Messenger Transport SDK and logs connection state, message events, and transport events in a single screen.

## Region default

`deployment.properties` is seeded for `apse-2` with `deploymentDomain=mypurecloud.com.au`.

## First run

1. Install Xcode and CocoaPods.
2. From this folder run `pod install`.
3. Open `iosApp.xcworkspace` in Xcode.
4. Edit `../deployment.properties` or type values directly in the app UI.
5. Run the app on a simulator or device.

## Notes

- The app uses the official `GenesysCloudMessengerTransport` CocoaPod.
- Auth and push flows were stripped out to keep this focused on transport logging.
- If you change the deployment or region in the UI, the app rebuilds the transport client on the next action.
