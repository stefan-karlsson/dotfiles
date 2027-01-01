# Official installation channels for workstation applications

Managed workstation applications come from Ubuntu packages, from a vendor's official apt channel when it publishes a stable one, and from a current vendor or Snapcrafters Snap when there is no suitable APT repository. Use a vendor `.deb` when the available Snap is behind the vendor release or prevents the app from using files it needs. Command-line tools come from their vendor's official installer where that is the supported distribution path.

A direct package is admitted on a vendor-published checksum or signature. When a vendor publishes neither, the package comes only from the official HTTPS download URL and the limitation is stated where the package is declared. Flatpak is not used.
