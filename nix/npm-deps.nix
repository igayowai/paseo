# npm dependencies for the Nix packages, taken straight from package-lock.json.
#
# Each registry tarball is its own fixed-output fetch, keyed by the `integrity`
# npm already recorded for it. There is no aggregate hash to keep in sync, so
# any lockfile change (a dependency bump, a release version bump) builds as
# committed, on every branch and tag.
#
# nixpkgs' importNpmLock is not used for the lockfile rewrite: it also rewrites
# the root package.json dependencies to store paths, which npm rejects against
# our `overrides` (EOVERRIDE), and it drops `link`, which turns workspace
# symlinks into copies of unbuilt sources. Only its install hook is reused.
{
  lib,
  fetchurl,
  runCommand,
}:
let
  packageLock = lib.importJSON ../package-lock.json;

  isRegistryTarball = module: builtins.match "https?://.*" (module.resolved or "") != null;

  fromStore =
    path: module:
    if isRegistryTarball module then
      module
      // {
        resolved = "file:${
          fetchurl {
            url = module.resolved;
            hash = module.integrity;
          }
        }";
      }
    else if lib.hasInfix "node_modules/" path && !(module.link or false) && !(module.inBundle or false) then
      throw "package-lock.json: ${path} has no registry tarball URL. Run `node scripts/fix-lockfile.mjs`."
    else
      module;
in
runCommand "paseo-npm-deps"
  {
    passAsFile = [ "packageLock" ];
    packageLock = builtins.toJSON (
      packageLock // { packages = lib.mapAttrs fromStore packageLock.packages; }
    );
  }
  ''
    mkdir $out
    cp ${../package.json} $out/package.json
    cp "$packageLockPath" $out/package-lock.json
  ''
