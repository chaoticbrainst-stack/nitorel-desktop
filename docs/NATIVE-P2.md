# Native P2 component foundation

PanelFrame is the shared QML frame for the approved layout. Capture surfaces emit a request only if a provider is available and do not clear drafts until an explicit successful response. Provider contracts are documented separately.

These components are not wired into Panel.qml or installed by the existing P0 installer yet. No Qt runtime test has been performed. P0/P1 compositor verification remains mandatory before replacing the working shell entry point. Next: validate these components in the target Qt runtime, integrate them with the installer and then connect verified providers. No automatic theme or live data claims.
