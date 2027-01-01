# Replace the Image Signing Key

**Status:** planned, not started. **Written:** 2027-01-01.
**Finish steps 1 and 2 by:** 2027-12-31.

Each step is a separate session, and it's safe to stop for weeks between them.
An agent picking this up: do one step at a time, when the maintainer asks.

| Step | What | When | Done |
|---|---|---|---|
| 1 | Trust the old and the new key | Any time | [ ] |
| 2 | Sign with the new key | After the PC **and** the VM have booted step 1 | [ ] |
| 3 | Stop trusting the old key | About 90 days after step 2 | [ ] |

## Why

Images are signed with an ECDSA P-256 key. On 2026-12-30
[NIST](https://csrc.nist.gov/News/2026/accelerating-cryptographic-algorithm-transition)
deprecated elliptic curves under 384 bits (P-256, Ed25519) and will disallow
them for new signatures after 2027
([timelines](https://csrc.nist.gov/projects/crypto-transitions/timelines)).

It isn't an emergency. No attack on a real system had been described when this
was written, and a forged signature is only useful to someone who can also
replace the image in the registry or on its way to the machine. If a practical
attack on P-256 is published, do steps 1 and 2 straight away.

## Decisions

- **RSA-4096.** NIST accepts it through 2028 and deprecates it from 2029, so
  this key is a stopgap until post-quantum signatures work here (see "Later").
- **Not P-384.** With cosign v2.6.6 the containers policy check rejects it: that
  check always uses SHA-256, and the P-384 signature didn't verify with it.
- **Two keys during the change.** A machine that trusts only the old key refuses
  every image signed with the new one, and can't update its way out.
  `policy.json` takes a list (`keyPaths`), so machines learn the new key first.
- **A second GitHub secret,** `SIGNING_SECRET_RSA`, instead of overwriting
  `SIGNING_SECRET`. GitHub never shows a secret again, so this makes undoing
  step 2 a plain revert.

Tested 2026-12-31 and 2027-01-01 with throwaway keys, a local registry, cosign
v2.6.6 and the PC's skopeo 1.25.1:

| Signed with | Policy: old key only | Policy: both keys | Policy: new key only |
|---|---|---|---|
| Old (P-256) | accepted | accepted | rejected |
| New (RSA-4096) | rejected | accepted | accepted |

**Not tested:** `keyPaths` with the skopeo version on GitHub's runners. Step 1's
own build tests it, and a failure there stops before any release tag moves.

## Before Each Step

- [ ] Re-read the NIST timelines page and the "Signing" section of
  [AGENTS.md](../AGENTS.md). If cosign is no longer v2, repeat the test above.
- [ ] `git pull --rebase`, and check that the last build on `main` passed.
- [ ] On the PC and the VM, the policy file must be the image's own. An edited
  copy in `/etc` is kept during updates and would never learn the new key:

  ```bash
  cmp /etc/containers/policy.json /usr/etc/containers/policy.json && echo same
  ```

## Step 1: Trust Both Keys

**Make the key** (the maintainer, in their own terminal; no agent sees the
private key). The folder is in memory only:

```bash
umask 077
mkdir "$XDG_RUNTIME_DIR/signing"
cd "$XDG_RUNTIME_DIR/signing"
openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:4096 -out key.pem
COSIGN_PASSWORD="" cosign import-key-pair --key key.pem --output-key-prefix signing
```

The password is empty because the workflow doesn't pass one to cosign.

- [ ] Save `signing.key` in the password manager, next to the current key.
  Check there that the **current** private key is really saved too.
- [ ] Add `signing.key` to GitHub as `SIGNING_SECRET_RSA` (repository Settings →
  Secrets and variables → Actions).
- [ ] Copy `signing.pub` into the repo as
  `system_files/etc/pki/containers/greatlem0n-os-rsa.pub`.
- [ ] Delete the folder: `rm -r "$XDG_RUNTIME_DIR/signing"`.

**Change the repo** (one commit):

- [ ] `system_files/etc/containers/policy.json`, our repo's rule: replace
  `keyPath` with

  ```json
  "keyPaths": [
      "/etc/pki/containers/greatlem0n-os.pub",
      "/etc/pki/containers/greatlem0n-os-rsa.pub"
  ],
  ```

- [ ] `build/99-checks.sh`: add the new file to `require_file`, and the same
  `keyPaths` list to the check that compares our whole rule.
- [ ] `.github/workflows/build.yml`, "Verify signature with containers policy":
  `map(.keyPath |= $root + .)` becomes `map(.keyPaths |= map($root + .))`.
  Update the comment above it.
- [ ] Docs: "Signing" in AGENTS.md, `system_files/README.md`, and "Signed
  updates" plus the date in README.md.
- [ ] `just lint`, `just build`, then push. The build must pass "Verify signature
  with containers policy".

**Update both machines**, the VM first. It's normally off, so it's the one to
forget. After the reboot, on each:

- [ ] This prints both key paths:

  ```bash
  jq '.transports.docker["ghcr.io/isaiahaguilera/greatlem0n-os"][0].keyPaths' /etc/containers/policy.json
  ```

- [ ] `ls /etc/pki/containers/greatlem0n-os-rsa.pub` finds the file.

**Undo:** revert the commit. Images are still signed with the old key.

## Step 2: Sign With the New Key

Don't start until both machines passed step 1's checks.

- [ ] `.github/workflows/build.yml`: in "Sign container image", use
  `secrets.SIGNING_SECRET_RSA`; in "Check the signing key", compare `cosign.pub`
  with `${IMAGE_NAME}-rsa.pub`.
- [ ] Replace `cosign.pub` with the new public key.
- [ ] Update "Signing" in AGENTS.md. Push, and wait for the build.
- [ ] Check which key signed the release. The build accepts both, so it can't
  tell you:

  ```bash
  cosign verify --key cosign.pub ghcr.io/isaiahaguilera/greatlem0n-os:stable >/dev/null && echo "new key"
  ```

- [ ] VM: `sudo bootc upgrade` downloads the image; reboot, then check
  `bootc status`.
- [ ] PC: the same.

**Undo:** revert the commit. Machines trust both keys, so nothing gets stuck.

**If a machine refuses the update** ("cryptographic signature verification
failed"), it missed step 1. It keeps running its current image. Undo step 2,
let it update to a step 1 image, then try again.

## Step 3: Stop Trusting the Old Key

This is what ends the P-256 risk: until then a forged P-256 signature would
still be accepted. Waiting about 90 days lets `clean.yml` delete most images
signed with the old key. Any that remain can't be switched to afterwards.

- [ ] Check that both machines run an image built after step 2.
- [ ] `policy.json`: back to one `keyPath`, `greatlem0n-os-rsa.pub`. Make the same
  change in `build/99-checks.sh`, and undo step 1's `build.yml` change.
- [ ] Delete `system_files/etc/pki/containers/greatlem0n-os.pub`, then update the
  docs listed in step 1.
- [ ] Push. Update the VM, then the PC, **twice each**: the second update is the
  first one checked by the new policy.
- [ ] Delete `SIGNING_SECRET` on GitHub, and the old key in the password manager.
- [ ] Mark this plan done here and in AGENTS.md.

**Undo:** revert the commit, before deleting the old secret.

## Other Repo

[eaglesnest-os](https://github.com/isaiahaguilera/eaglesnest-os) signs with its
own P-256 key and needs the same three steps and its own new key. Do it after
step 2 works here. **Every** machine running it must boot its step 1 image before
its step 2, so list them first.

## Later

By the end of 2028, look for a post-quantum replacement (ML-DSA). It needs
support in cosign **and** in the containers library bootc and skopeo use. Test
it the same way, including the "both keys" case.
