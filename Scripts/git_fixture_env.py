"""Keep a self-test's git fixture out of the caller's repository.

Git exports `GIT_DIR` and `GIT_INDEX_FILE` to a hook, and from a linked worktree both are absolute
paths into the real repository. They override `cwd=` and `git -C`, so a fixture built in a temp
dir under that environment commits, tags, branches and reconfigures the real repository instead
(#3571). Call `isolate()` before the first git command of any fixture.

`decoy_failure()` is the matching self-test case: it poisons the environment the way a hook does,
pointing at a throwaway repository, runs the fixture builder and reports what changed there.
"""

import hashlib
import os
import subprocess
import tempfile


def isolate():
    """Drop from `os.environ` every variable that ties git to a repository or an identity."""
    local = subprocess.run(["git", "rev-parse", "--local-env-vars"], check=True,
                           capture_output=True, text=True).stdout.split()
    for name in list(os.environ):
        if name in local or name.startswith(("GIT_AUTHOR_", "GIT_COMMITTER_")):
            del os.environ[name]


def _git(cwd, *args):
    return subprocess.run(["git", *args], cwd=cwd, check=True, capture_output=True,
                          text=True).stdout


def _snapshot(main, linked):
    with open(os.path.join(main, ".git", "worktrees", "linked", "index"), "rb") as handle:
        index = hashlib.sha256(handle.read()).hexdigest()
    return {
        "config": _git(main, "config", "--local", "--list"),
        "refs": _git(main, "for-each-ref"),
        "HEAD": _git(linked, "rev-parse", "--symbolic-full-name", "HEAD"),
        "index": index,
        "files": sorted(os.listdir(linked)),
    }


def decoy_failure(build):
    """Run `build()` with git pointed at a decoy linked worktree. Returns None if it was left alone.

    `build` takes no arguments and must build its fixture in a temp dir of its own. The caller's
    environment is restored afterwards.
    """
    saved = dict(os.environ)
    try:
        isolate()
        with tempfile.TemporaryDirectory(prefix="git-decoy-") as scratch:
            main = os.path.join(scratch, "main")
            linked = os.path.join(scratch, "linked")
            os.mkdir(main)
            _git(main, "init", "-q")
            _git(main, "-c", "user.name=d", "-c", "user.email=d@example.invalid", "commit", "-q",
                 "--no-verify", "--no-gpg-sign", "--allow-empty", "-m", "decoy")
            _git(main, "worktree", "add", "-q", "-b", "decoy-side", linked)
            before = _snapshot(main, linked)
            git_dir = os.path.join(main, ".git", "worktrees", "linked")
            os.environ["GIT_DIR"] = git_dir
            os.environ["GIT_INDEX_FILE"] = os.path.join(git_dir, "index")
            error = None
            try:
                build()
            except Exception as exc:  # noqa: BLE001
                error = "the fixture raised %r" % (exc,)
            isolate()
            after = _snapshot(main, linked)
            changed = [key for key in before if before[key] != after[key]]
            if changed:
                return "the fixture changed the decoy repository: %s" % ", ".join(changed)
            return error
    finally:
        os.environ.clear()
        os.environ.update(saved)
