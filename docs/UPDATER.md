# Native Windows updater — release candidate
Independent of third-party management agents. Sunday 02:00–05:00 device time, staggered once per week. Portal command polling every five minutes is not a release check. Unenrolled devices check the GitHub stable release; enrolled devices require a company policy target for automatic installation and support explicit manual version commands. Signed releases must be strictly newer than installed.

## Release trust and deployment gates
The current unsigned release is not an update source. Before release, create an RSA 3072-bit or stronger signing key in a trusted administrative environment, securely store the private XML key in the protected repository Actions secret VUEON_RELEASE_PRIVATE_KEY_XML, and distribute only the independently verified public XML key to administrators. Do not commit or chat the private key. Sign exactly the validated ZIP manifest using Tools/New-UpdateManifest.ps1. Release manifest and signature are separate assets. The package checksum alone is not authorization.

On a representative Windows machine, verify player installation ACL/ownership first; unsafe/custom paths cause provisioning to fail, not be silently changed. As administrator from a trusted extracted release, invoke:

    .\Updater\Install-Updater.ps1 -ReleasePublicKey C:\Trusted\release-public.xml

Weekly checking is on unless -DisableWeekly is supplied. Portal enrollment: use Screen > Controls > Windows player updates to generate a one-time code, then run the installed Connect-Portal.ps1 elevated and enter it when prompted. Existing screen pairing and browser profile are unchanged. Uninstall the player only after disabling/unregistering the VueOnPlayer-Update task. The updater does not self-update, install Windows patches, change credentials, or rerun provisioning.

Before rollout, validate an actual signed upgrade, damaged ZIP, wrong signing key, maintenance deferral, interrupted update/rollback, offline/reconnected portal, and paired playback on Windows Home and Pro. Local task/process/file indicators do not prove playback. Rollout remains paused until explicit policy and pilot acceptance.
