# FortiClient is pinned to the branch the company EMS supports

FortiClient tracks the latest stable package on the newest branch verified with the company FortiClient EMS. The 7.4 branch supersedes 7.2 after FortiClient 7.4.9 registered successfully. The company EMS can reject an unsupported client with `FCT version is not supported`, leaving the laptop without the VPN and compliance configuration the EMS pushes.

APT applies patch updates and can upgrade a client from an older branch. The repository data names the superseded branches so chezmoi can replace their source files. A client newer than the supported branch's candidate is purged before installing the supported package, since APT does not downgrade it automatically.
