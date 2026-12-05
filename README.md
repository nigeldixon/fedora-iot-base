# fedora-iot-base

A [bootc](https://bootc.dev) base image for Fedora IoT appliances on
**Raspberry Pi (arm64)**. Every appliance image derives from this one so it gets
the same Fedora IoT base, shared command-line tools, update policy, and build
pipeline. [`fedora-iot-nginx`](https://github.com/nigeldixon/fedora-iot-nginx) is
the first image built on top of it.

The published image is `ghcr.io/nigeldixon/fedora-iot-base:latest`, built for
`linux/arm64` by GitHub Actions.

> **Opinionated build.** This image is assembled around the owner's own
> preferred toolset and defaults. The package list reflects one person's
> day-to-day preferences, not a generic Fedora IoT baseline, and will change
> over time.

## What is in the image

- Base: `quay.io/fedora/fedora-iot:45` (Fedora IoT bootc image)
- Shared CLI tools: `atuin`, `git`, `neovim`
- `bootc-fetch-apply-updates.timer`, enabled with a 04:00 maintenance window
- `system_files/` copied over the root filesystem at build time

Fedora IoT already provides `bootc`, `rpm-ostree`, `dnf5`, `systemd`, `sshd`,
`tmux`, and the usual base OS utilities. This repository only adds the tools
that should be consistent across every appliance.

`podman`, `skopeo`, and the container runtime are present because `bootc` and
`rpm-ostree` hard-require them; they cannot be removed without breaking the
package set. Nothing in this base enables the podman socket or adds container
tooling, and appliance images should not add any unless the appliance actually
runs containers.

## Tools installed here

| Package | Why it is in the base |
| --- | --- |
| `atuin` | Shell history available on every host |
| `git` | Version control for daily work |
| `neovim` | Editor available on every host |

`tmux` is not listed because Fedora IoT already includes it. The list is
deliberately small, reflects the owner's preferences, and will grow as common
needs show up. Add packages to `build_files/build.sh`; put appliance-specific
packages in the image that derives from this one. Tools that Fedora does not
package (for example `starship` and `zellij`) are added separately when needed.

Weak dependencies are disabled for this install to keep the image small. If a
tool needs one of its recommended packages, add that package explicitly.

## Using this as a base

Point a derived image at the published base:

```dockerfile
FROM ghcr.io/nigeldixon/fedora-iot-base:latest
```

Then add only what that appliance needs in its own `build_files/build.sh`. The
derived build inherits the toolset, the update timer, and the `system_files/`
already copied into the base. Do not re-enable the base services in the child
image; enable only the services the appliance adds.

The image is currently built for `linux/arm64` only, so build derived images on
an arm64 runner or with `podman build --arch arm64`.

The base and its derived images each build on their own daily schedule. There is
no cross-repository ordering, so a derived image can be a day or two behind the
base after a Fedora or toolset change. That drift is accepted; the next daily
run picks up the new base.

## Deploying

Flash the official Fedora IoT 45 aarch64 raw image, boot it, then switch to this
image:

```bash
sudo bootc switch ghcr.io/nigeldixon/fedora-iot-base:latest
sudo reboot
```

The Raspberry Pi firmware and U-Boot live on the FAT boot partition and are not
replaced by `bootc switch`, so start from the Fedora IoT 45 raw image and stay on
45 for the life of the install. A future Fedora 46 release means reflashing the
raw image and switching the new install.

See the `fedora-iot-nginx` README for the full `arm-image-installer` write
procedure, including the Pi 4 `--target=rpi4` option.

## Setting the hostname

Set it on the running appliance, not in the base image:

```bash
sudo hostnamectl hostname pi-nginx
hostnamectl
```

This writes `/etc/hostname`, which is preserved across `bootc` updates. Give
each appliance a distinct name and a DHCP reservation so it keeps the same
address. To change the name later, run `hostnamectl hostname` again.

If an image should ship with a default name, add `system_files/etc/hostname`
containing the name; a runtime `hostnamectl hostname` still overrides it.

## Automatic updates

The image enables `bootc-fetch-apply-updates.timer`. The appliance checks for a
new image daily and applies it in a maintenance window: 04:00 local time with up
to 30 minutes of jitter. `bootc upgrade --apply` stages the update and reboots.

```bash
systemctl list-timers bootc-fetch-apply-updates.timer
sudo bootc status
sudo bootc upgrade --check
```

Apply immediately, or disable automatic updates:

```bash
sudo bootc upgrade --apply
sudo systemctl disable --now bootc-fetch-apply-updates.timer
```

## Image signatures

Images are signed with cosign. The public key is committed as `cosign.pub`:

```bash
cosign verify \
  --key cosign.pub \
  ghcr.io/nigeldixon/fedora-iot-base:latest
```

The GHCR package is public, so appliances can pull it without registry
credentials.

## Repository layout

| Path | Purpose |
| --- | --- |
| `Containerfile` | Defines the base image and runs the build script |
| `build_files/build.sh` | Installs the shared tools, enables services, copies `system_files/` |
| `system_files/` | Files copied verbatim into the image |
| `image.env` | Image name, organization, tags, and metadata used by `just` |
| `Justfile` | Local build, rechunk, and lint helpers |
| `.github/workflows/build.yml` | arm64 OCI build, GHCR push, and cosign signing |

## Build locally

Requirements: `podman`, `just`, and `jq`.

```bash
just build
```

On an x86_64 machine this produces an amd64 image, which is useful for testing
the Containerfile but cannot boot the Pi. To build the arm64 image locally on an
x86_64 host (requires `qemu-user-static`/binfmt):

```bash
podman build --arch arm64 --tag fedora-iot-base:latest .
```

CI builds natively on an arm64 runner, so the published `latest` is arm64.

To test a locally built image on a bootc system, load it into root's container
storage and switch:

```bash
sudo just build
sudo bootc switch --transport containers-storage localhost/fedora-iot-base:latest
sudo reboot
```

## Publishing

The `Build container image` workflow runs on every push to `main`, on a daily
schedule at 12:30 UTC, and on pull requests (build-only). On `main` it pushes
`ghcr.io/nigeldixon/fedora-iot-base` with the `latest` and date/SHA tags, then
signs the pushed digest.

The workflow uses `--pull=newer`, so scheduled builds pick up new Fedora IoT 45
base images and refreshed package versions. Derived images build on their own
schedules and may trail the base by a day or two. Dependabot and Renovate keep
the GitHub Actions pinned versions current.

### Signing key rotation

```bash
COSIGN_PASSWORD="" cosign generate-key-pair
```

Add `cosign.key` as the `SIGNING_SECRET` Actions secret, commit the new
`cosign.pub`, and delete the private key. Never commit `cosign.key`; it is
already listed in `.gitignore`.

## Disk images

This repository does **not** build SD-card images. `bootc-image-builder` has no
Raspberry Pi boot support, so the supported path is the official Fedora IoT
aarch64 raw image plus `bootc switch`, as described above.

## Linting and formatting

```bash
just check    # verify Justfile syntax
just lint     # shellcheck all shell scripts
just format   # shfmt all shell scripts
```
