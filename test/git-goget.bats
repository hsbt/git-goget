#!/usr/bin/env bats

SCRIPT_PATH="$BATS_TEST_DIRNAME/../git-goget"

setup() {
  # Create a temporary directory for tests
  export TEST_TEMP_DIR="$(mktemp -d)"
  export TEST_HOME="$TEST_TEMP_DIR/home"
  export HOME="$TEST_HOME"
  mkdir -p "$TEST_HOME"
  
  # Clear git-goget environment variables to avoid interference
  unset GIT_GOGET_ROOT
  
  # Set up isolated git config environment
  export GIT_CONFIG_NOSYSTEM=1
  export GIT_CONFIG_GLOBAL="$TEST_HOME/.gitconfig"
  touch "$GIT_CONFIG_GLOBAL"
  
  # Create a mock bin directory
  export MOCK_BIN_DIR="$TEST_TEMP_DIR/bin"
  mkdir -p "$MOCK_BIN_DIR"
  
  # Create a mock git script
  cat > "$MOCK_BIN_DIR/git" << 'EOF'
#!/bin/bash
if [[ "$1" == "clone" ]]; then
  url="$2"
  dest="$3"
  mkdir -p "$dest"
  cd "$dest"
  /usr/bin/git init .
  /usr/bin/git config user.name "Test User"
  /usr/bin/git config user.email "test@example.com"
  echo "Mock repository" > README.md
  /usr/bin/git add README.md
  /usr/bin/git commit -m "Initial commit"
  echo "Cloning '$url'..."
elif [[ "$1" == "pull" ]]; then
  echo "Already up to date."
elif [[ "$1" == "config" ]]; then
  # Pass through all git config commands to real git
  /usr/bin/git "$@"
else
  /usr/bin/git "$@"
fi
EOF
  chmod +x "$MOCK_BIN_DIR/git"
  
  # Add mock bin to PATH
  export PATH="$MOCK_BIN_DIR:$PATH"
}

teardown() {
  # Clean up git config
  git config --unset user.rootDirectory 2>/dev/null || true
  
  # Clean up the test directory
  rm -rf "$TEST_TEMP_DIR"
}

@test "version command shows version number" {
  run "$SCRIPT_PATH" version
  [ "$status" -eq 0 ]
  [[ "$output" =~ ^git-goget\ [0-9]+\.[0-9]+\.[0-9]+$ ]]
}

@test "help command shows usage information" {
  run "$SCRIPT_PATH" --help
  [ "$status" -eq 0 ]
  [[ "$output" =~ "Clone Git repositories to a structured directory layout" ]]
}

@test "clones repository with https URL" {
  run "$SCRIPT_PATH" "https://github.com/rails/rails"
  
  # Debug: show script output and exit status
  echo "# Script exit status: $status" >&3
  echo "# Script output: $output" >&3
  echo "# HOME: $HOME" >&3
  echo "# Contents of HOME:" >&3
  ls -la "$HOME" >&3 || echo "# HOME directory doesn't exist" >&3
  echo "# Contents of $HOME/src:" >&3
  ls -la "$HOME/src" >&3 || echo "# src directory doesn't exist" >&3
  echo "# Contents of $HOME/src/github.com:" >&3
  ls -la "$HOME/src/github.com" >&3 || echo "# github.com directory doesn't exist" >&3
  
  [ "$status" -eq 0 ]
  
  # Check that the directory structure was created
  [ -d "$HOME/src/github.com/rails/rails" ]
  [ -f "$HOME/src/github.com/rails/rails/README.md" ]
}

@test "clones repository with ssh URL" {
  run "$SCRIPT_PATH" "git@github.com:rails/rails.git"
  [ "$status" -eq 0 ]
  
  # Check that the directory structure was created
  [ -d "$HOME/src/github.com/rails/rails" ]
}

@test "clones GitLab repository" {
  run "$SCRIPT_PATH" "https://gitlab.com/gitlab-org/gitlab"
  [ "$status" -eq 0 ]
  
  # Check that the directory structure was created
  [ -d "$HOME/src/gitlab.com/gitlab-org/gitlab" ]
  [ -f "$HOME/src/gitlab.com/gitlab-org/gitlab/README.md" ]
}

@test "clones Bitbucket repository" {
  run "$SCRIPT_PATH" "https://bitbucket.org/atlassian/stash"
  [ "$status" -eq 0 ]
  
  # Check that the directory structure was created
  [ -d "$HOME/src/bitbucket.org/atlassian/stash" ]
  [ -f "$HOME/src/bitbucket.org/atlassian/stash/README.md" ]
}

@test "updates existing repository" {
  # First clone
  run "$SCRIPT_PATH" "https://github.com/rails/rails"
  [ "$status" -eq 0 ]
  
  # Second clone should update
  run "$SCRIPT_PATH" "https://github.com/rails/rails"
  [ "$status" -eq 0 ]
}

@test "handles invalid URL format" {
  run "$SCRIPT_PATH" "invalid-url"
  [ "$status" -eq 1 ]
  [[ "$output" =~ "Invalid Git URL format" ]]
}

@test "creates src directory structure" {
  run "$SCRIPT_PATH" "https://github.com/hsbt/test"
  [ "$status" -eq 0 ]
  
  # Check directory structure
  [ -d "$HOME/src" ]
  [ -d "$HOME/src/github.com" ]
  [ -d "$HOME/src/github.com/hsbt" ]
  [ -d "$HOME/src/github.com/hsbt/test" ]
}

@test "creates directory structure for different hosts" {
  run "$SCRIPT_PATH" "https://gitlab.com/hsbt/test"
  [ "$status" -eq 0 ]
  
  # Check GitLab directory structure
  [ -d "$HOME/src" ]
  [ -d "$HOME/src/gitlab.com" ]
  [ -d "$HOME/src/gitlab.com/hsbt" ]
  [ -d "$HOME/src/gitlab.com/hsbt/test" ]
}

@test "handles repository name with special characters" {
  run "$SCRIPT_PATH" "https://github.com/rails/rails.git"
  [ "$status" -eq 0 ]
  [ -d "$HOME/src/github.com/rails/rails" ]
}

@test "clones repository with --root option" {
  run "$SCRIPT_PATH" --root "$TEST_HOME/custom" "https://github.com/rails/rails"
  [ "$status" -eq 0 ]
  
  # Check that the directory structure was created in custom location
  [ -d "$TEST_HOME/custom/github.com/rails/rails" ]
  [ -f "$TEST_HOME/custom/github.com/rails/rails/README.md" ]
}

@test "updates existing repository with --root option" {
  # First clone
  run "$SCRIPT_PATH" --root "$TEST_HOME/custom" "https://github.com/rails/rails"
  [ "$status" -eq 0 ]
  
  # Second clone should update
  run "$SCRIPT_PATH" --root "$TEST_HOME/custom" "https://github.com/rails/rails"
  [ "$status" -eq 0 ]
}

@test "shows error when no argument provided" {
  run "$SCRIPT_PATH"
  [ "$status" -eq 1 ]
  [[ "$output" =~ "Clone Git repositories to a structured directory layout" ]]
}

@test "uses git config user.rootDirectory when set" {
  # Set git config user.rootDirectory
  git config user.rootDirectory "$TEST_HOME/git-config-root"
  
  run "$SCRIPT_PATH" "https://github.com/rails/rails"
  [ "$status" -eq 0 ]
  
  # Check that the directory structure was created in git config location
  [ -d "$TEST_HOME/git-config-root/github.com/rails/rails" ]
  [ -f "$TEST_HOME/git-config-root/github.com/rails/rails/README.md" ]
}

@test "--root option overrides git config user.rootDirectory" {
  # Set git config user.rootDirectory
  git config user.rootDirectory "$TEST_HOME/git-config-root"
  
  run "$SCRIPT_PATH" --root "$TEST_HOME/explicit-root" "https://github.com/rails/rails"
  [ "$status" -eq 0 ]
  
  # Check that the directory structure was created in explicit root location
  [ -d "$TEST_HOME/explicit-root/github.com/rails/rails" ]
  [ -f "$TEST_HOME/explicit-root/github.com/rails/rails/README.md" ]
  
  # Git config location should not be used
  [ ! -d "$TEST_HOME/git-config-root/github.com/rails/rails" ]
}

@test "falls back to ~/src when no git config user.rootDirectory and no --root" {
  # Ensure no git config user.rootDirectory is set
  git config --unset user.rootDirectory 2>/dev/null || true
  
  run "$SCRIPT_PATH" "https://github.com/rails/rails"
  [ "$status" -eq 0 ]
  
  # Check that the directory structure was created in default location
  [ -d "$HOME/src/github.com/rails/rails" ]
  [ -f "$HOME/src/github.com/rails/rails/README.md" ]
}

@test "uses GIT_GOGET_ROOT environment variable when set" {
  # Set GIT_GOGET_ROOT environment variable
  export GIT_GOGET_ROOT="$TEST_HOME/env-root"
  
  run "$SCRIPT_PATH" "https://github.com/rails/rails"
  [ "$status" -eq 0 ]
  
  # Check that the directory structure was created in environment variable location
  [ -d "$TEST_HOME/env-root/github.com/rails/rails" ]
  [ -f "$TEST_HOME/env-root/github.com/rails/rails/README.md" ]
  
  unset GIT_GOGET_ROOT
}

@test "GIT_GOGET_ROOT overrides git config user.rootDirectory" {
  # Set both environment variable and git config
  export GIT_GOGET_ROOT="$TEST_HOME/env-root"
  git config user.rootDirectory "$TEST_HOME/git-config-root"
  
  run "$SCRIPT_PATH" "https://github.com/rails/rails"
  [ "$status" -eq 0 ]
  
  # Check that environment variable takes priority
  [ -d "$TEST_HOME/env-root/github.com/rails/rails" ]
  [ -f "$TEST_HOME/env-root/github.com/rails/rails/README.md" ]
  
  # Git config location should not be used
  [ ! -d "$TEST_HOME/git-config-root/github.com/rails/rails" ]
  
  unset GIT_GOGET_ROOT
}

@test "--root option overrides GIT_GOGET_ROOT environment variable" {
  # Set GIT_GOGET_ROOT environment variable
  export GIT_GOGET_ROOT="$TEST_HOME/env-root"
  
  run "$SCRIPT_PATH" --root "$TEST_HOME/explicit-root" "https://github.com/rails/rails"
  [ "$status" -eq 0 ]
  
  # Check that --root option takes highest priority
  [ -d "$TEST_HOME/explicit-root/github.com/rails/rails" ]
  [ -f "$TEST_HOME/explicit-root/github.com/rails/rails/README.md" ]
  
  # Environment variable location should not be used
  [ ! -d "$TEST_HOME/env-root/github.com/rails/rails" ]
  
  unset GIT_GOGET_ROOT
}

@test "skips a repository that no longer answers" {
  cat > "$MOCK_BIN_DIR/git" << 'EOF'
#!/bin/bash
if [[ "$1" == "clone" ]]; then
  echo "fatal: repository not found" >&2
  exit 128
elif [[ "$1" == "ls-remote" ]]; then
  exit 128
else
  /usr/bin/git "$@"
fi
EOF
  chmod +x "$MOCK_BIN_DIR/git"

  run "$SCRIPT_PATH" "https://github.com/username/my_gem"
  [ "$status" -eq 3 ]
  [[ "$output" =~ "Skipped: repository is unreachable" ]]
  [ ! -d "$HOME/src/github.com/username/my_gem" ]
}

@test "reports the git error when a reachable repository fails to clone" {
  cat > "$MOCK_BIN_DIR/git" << 'EOF'
#!/bin/bash
if [[ "$1" == "clone" ]]; then
  echo "fatal: fsck error in packed object" >&2
  exit 128
elif [[ "$1" == "ls-remote" ]]; then
  exit 0
else
  /usr/bin/git "$@"
fi
EOF
  chmod +x "$MOCK_BIN_DIR/git"

  run "$SCRIPT_PATH" "https://github.com/rails/rails"
  [ "$status" -eq 1 ]
  [[ "$output" =~ "Failed to clone repository" ]]
  [[ "$output" =~ "fsck error in packed object" ]]
}

# Builds a real checkout whose upstream renamed its default branch from master
# to main, which is the state a plain "git pull" cannot get out of.
setup_renamed_upstream() {
  local dest_dir="$1"
  local upstream="$TEST_TEMP_DIR/upstream.git"
  local seed="$TEST_TEMP_DIR/seed"

  /usr/bin/git init -q --bare -b master "$upstream"
  /usr/bin/git init -q -b master "$seed"
  /usr/bin/git -C "$seed" config user.email "test@example.com"
  /usr/bin/git -C "$seed" config user.name "Test User"
  echo "Seed" > "$seed/README.md"
  /usr/bin/git -C "$seed" add README.md
  /usr/bin/git -C "$seed" commit -q -m "Initial commit"
  /usr/bin/git -C "$seed" push -q "$upstream" master

  mkdir -p "$(dirname "$dest_dir")"
  /usr/bin/git clone -q "$upstream" "$dest_dir"
  /usr/bin/git -C "$dest_dir" config user.email "test@example.com"
  /usr/bin/git -C "$dest_dir" config user.name "Test User"

  /usr/bin/git -C "$upstream" branch -m master main
  /usr/bin/git -C "$upstream" symbolic-ref HEAD refs/heads/main

  cat > "$MOCK_BIN_DIR/git" << 'EOF'
#!/bin/bash
exec /usr/bin/git "$@"
EOF
  chmod +x "$MOCK_BIN_DIR/git"
}

@test "follows the remote's new default branch when the old one is gone" {
  dest="$HOME/src/github.com/example/renamed"
  setup_renamed_upstream "$dest"

  run "$SCRIPT_PATH" "https://github.com/example/renamed"
  [ "$status" -eq 0 ]
  [ "$(/usr/bin/git -C "$dest" symbolic-ref --short HEAD)" = "main" ]
}

@test "leaves a checkout with uncommitted changes alone" {
  dest="$HOME/src/github.com/example/renamed"
  setup_renamed_upstream "$dest"
  echo "work in progress" >> "$dest/README.md"

  run "$SCRIPT_PATH" "https://github.com/example/renamed"
  [ "$status" -eq 4 ]
  [[ "$output" =~ "Skipped: uncommitted changes" ]]
  [ "$(/usr/bin/git -C "$dest" symbolic-ref --short HEAD)" = "master" ]
}

@test "leaves a checkout holding commits the remote does not have alone" {
  dest="$HOME/src/github.com/example/renamed"
  setup_renamed_upstream "$dest"
  echo "local only" > "$dest/local.md"
  /usr/bin/git -C "$dest" add local.md
  /usr/bin/git -C "$dest" commit -q -m "Local commit"

  run "$SCRIPT_PATH" "https://github.com/example/renamed"
  [ "$status" -eq 4 ]
  [[ "$output" =~ "Skipped: commits not on the remote" ]]
  [ "$(/usr/bin/git -C "$dest" symbolic-ref --short HEAD)" = "master" ]
}

# Serves a bare repository under a URL that parse_git_url accepts, so the real
# git clones and pulls it without leaving the machine.
setup_local_upstream() {
  local url="$1"
  local upstream="$TEST_TEMP_DIR/upstream.git"

  /usr/bin/git init -q --bare -b main "$upstream"
  /usr/bin/git config --global "url.$upstream.insteadOf" "$url"

  cat > "$MOCK_BIN_DIR/git" << 'EOF'
#!/bin/bash
exec /usr/bin/git "$@"
EOF
  chmod +x "$MOCK_BIN_DIR/git"
}

@test "skips cloning a repository nobody has pushed to" {
  setup_local_upstream "https://github.com/example/empty"

  run "$SCRIPT_PATH" "https://github.com/example/empty"
  [ "$status" -eq 3 ]
  [ "$output" = "Skipped: repository is empty: https://github.com/example/empty" ]
  [ ! -d "$HOME/src/github.com/example/empty" ]
}

@test "skips updating a checkout whose repository nobody has pushed to" {
  setup_local_upstream "https://github.com/example/empty"
  dest="$HOME/src/github.com/example/empty"
  mkdir -p "$(dirname "$dest")"
  /usr/bin/git clone -q "https://github.com/example/empty" "$dest" 2>/dev/null

  run "$SCRIPT_PATH" "https://github.com/example/empty"
  [ "$status" -eq 3 ]
  [ "$output" = "Skipped: repository is empty: https://github.com/example/empty" ]
  [ -d "$dest/.git" ]
}

@test "keeps a clone whose remote HEAD names a missing branch" {
  setup_local_upstream "https://github.com/example/headless"
  seed="$TEST_TEMP_DIR/seed"
  /usr/bin/git init -q -b develop "$seed"
  /usr/bin/git -C "$seed" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m "Initial commit"
  /usr/bin/git -C "$seed" push -q "$TEST_TEMP_DIR/upstream.git" develop

  run "$SCRIPT_PATH" "https://github.com/example/headless"
  [ "$status" -eq 0 ]
  [ -d "$HOME/src/github.com/example/headless/.git" ]
}

# Records the URL handed to git clone, which a successful clone otherwise keeps
# to itself now that its output is captured rather than printed.
record_clone_url() {
  cat > "$MOCK_BIN_DIR/git" << 'EOF'
#!/bin/bash
if [[ "$1" == "clone" ]]; then
  echo "$2" > "$TEST_TEMP_DIR/clone-url"
  mkdir -p "$3"
  cd "$3"
  /usr/bin/git init -q .
  /usr/bin/git -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m "Initial commit"
else
  /usr/bin/git "$@"
fi
EOF
  chmod +x "$MOCK_BIN_DIR/git"
}

@test "drops a fragment before cloning" {
  record_clone_url

  run "$SCRIPT_PATH" "https://github.com/rails/rails#readme"
  [ "$status" -eq 0 ]
  [ "$(cat "$TEST_TEMP_DIR/clone-url")" = "https://github.com/rails/rails" ]
  [ -d "$HOME/src/github.com/rails/rails" ]
  [ ! -e "$HOME/src/github.com/rails/rails#readme" ]
}

@test "drops a query string before cloning" {
  record_clone_url

  run "$SCRIPT_PATH" "https://github.com/rails/rails?tab=readme-ov-file"
  [ "$status" -eq 0 ]
  [ "$(cat "$TEST_TEMP_DIR/clone-url")" = "https://github.com/rails/rails" ]
  [ -d "$HOME/src/github.com/rails/rails" ]
}

# The host only decides the directory, so the URL keeps the www that resolves.
@test "ignores a www prefix on the host" {
  record_clone_url

  run "$SCRIPT_PATH" "https://www.github.com/rails/rails"
  [ "$status" -eq 0 ]
  [ "$(cat "$TEST_TEMP_DIR/clone-url")" = "https://www.github.com/rails/rails" ]
  [ -d "$HOME/src/github.com/rails/rails" ]
  [ ! -d "$HOME/src/www.github.com" ]
}

# A checkout of an upstream with one commit, cloned before any audit is set, and
# an audit that declines a commit whose tree holds a file named "bad".
setup_audited() {
  URL="https://github.com/example/audited"
  DEST="$HOME/src/github.com/example/audited"
  SEED="$TEST_TEMP_DIR/seed"
  setup_local_upstream "$URL"
  git config --global user.name "Test User"
  git config --global user.email "test@example.com"

  git init -q -b main "$SEED"
  git -C "$SEED" remote add origin "$TEST_TEMP_DIR/upstream.git"
  publish README.md

  cat > "$TEST_TEMP_DIR/audit" << 'EOF'
#!/bin/bash
echo "$PWD|$*" >> "$HOME/audit.log"
if git -C "$1" cat-file -e "$2:bad" 2>/dev/null; then
  echo "  found bad"
  exit 1
fi
EOF
  chmod +x "$TEST_TEMP_DIR/audit"
}

enable_audit() {
  git config --global goget.audit "$TEST_TEMP_DIR/audit"
}

publish() {
  echo "$1" > "$SEED/$1"
  git -C "$SEED" add "$1"
  git -C "$SEED" commit -q -m "Add $1"
  git -C "$SEED" push -q origin HEAD:main
}

@test "audit lets a clone and a fast-forward through" {
  setup_audited
  enable_audit
  run "$SCRIPT_PATH" "$URL"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ -f "$DEST/README.md" ]
  [ -z "$(git -C "$DEST" status --porcelain)" ]

  old=$(git -C "$DEST" rev-parse HEAD)
  publish good
  run "$SCRIPT_PATH" "$URL"
  [ "$status" -eq 0 ]
  [ -f "$DEST/good" ]
  new=$(git -C "$SEED" rev-parse HEAD)
  [ "$(tail -1 "$HOME/audit.log")" = "/|$DEST $new $old" ]
}

@test "audit is not run when nothing is new" {
  setup_audited
  "$SCRIPT_PATH" "$URL"
  enable_audit
  run "$SCRIPT_PATH" "$URL"
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/audit.log" ]
}

@test "a declined clone is held without a checkout until accepted" {
  setup_audited
  enable_audit
  publish bad
  run "$SCRIPT_PATH" "$URL"
  [ "$status" -eq 5 ]
  [[ "$output" =~ "found bad" ]] || false
  [ "$(ls -A "$DEST")" = ".git" ]

  run "$SCRIPT_PATH" "$URL"
  [ "$status" -eq 5 ]
  [[ "$output" =~ "found bad" ]] || false
  [ "$(ls -A "$DEST")" = ".git" ]

  run "$SCRIPT_PATH" --accept "$URL"
  [ "$status" -eq 0 ]
  [ -f "$DEST/bad" ]
  [ -z "$(git -C "$DEST" status --porcelain)" ]
  [ -z "$(git -C "$DEST" for-each-ref refs/goget)" ]
}

@test "a held clone is checked out once the upstream is clean again" {
  setup_audited
  enable_audit
  publish bad
  run "$SCRIPT_PATH" "$URL"
  [ "$status" -eq 5 ]
  git -C "$SEED" rm -q bad
  publish good
  run "$SCRIPT_PATH" "$URL"
  [ "$status" -eq 0 ]
  [ -f "$DEST/good" ]
  [ ! -e "$DEST/bad" ]
  [ "$(git -C "$DEST" rev-parse HEAD)" = "$(git -C "$SEED" rev-parse HEAD)" ]
}

@test "a declined update stays put until accepted" {
  setup_audited
  "$SCRIPT_PATH" "$URL"
  enable_audit
  old=$(git -C "$DEST" rev-parse HEAD)
  publish bad
  run "$SCRIPT_PATH" "$URL"
  [ "$status" -eq 5 ]
  [ "$(git -C "$DEST" rev-parse HEAD)" = "$old" ]
  [ ! -e "$DEST/bad" ]

  run "$SCRIPT_PATH" --accept "$DEST"
  [ "$status" -eq 0 ]
  [ -f "$DEST/bad" ]
  [ -z "$(git -C "$DEST" for-each-ref refs/goget)" ]
  run "$SCRIPT_PATH" --accept "$DEST"
  [ "$status" -eq 1 ]
}

@test "accepting covers only the commit that was held" {
  setup_audited
  "$SCRIPT_PATH" "$URL"
  enable_audit
  old=$(git -C "$DEST" rev-parse HEAD)
  publish bad
  run "$SCRIPT_PATH" "$URL"
  [ "$status" -eq 5 ]
  publish later
  git -C "$DEST" fetch -q
  run "$SCRIPT_PATH" --accept "$URL"
  [ "$status" -eq 5 ]
  [ "$(git -C "$DEST" rev-parse HEAD)" = "$old" ]
}

@test "a broken audit fails instead of passing" {
  setup_audited
  "$SCRIPT_PATH" "$URL"
  git config --global goget.audit "$TEST_TEMP_DIR/missing"
  old=$(git -C "$DEST" rev-parse HEAD)
  publish good
  run "$SCRIPT_PATH" "$URL"
  [ "$status" -eq 1 ]
  [[ "$output" =~ "Audit command exited with 127" ]] || false
  [ "$(git -C "$DEST" rev-parse HEAD)" = "$old" ]
}

@test "an audited update keeps local commits and uncommitted work" {
  setup_audited
  "$SCRIPT_PATH" "$URL"
  enable_audit
  git config --global rebase.autoStash true
  echo local > "$DEST/local"
  git -C "$DEST" add local
  git -C "$DEST" commit -q -m "Local commit"
  echo dirty >> "$DEST/README.md"
  publish good
  run "$SCRIPT_PATH" "$URL"
  [ "$status" -eq 0 ]
  [ -f "$DEST/good" ]
  [ "$(git -C "$DEST" log -1 --format=%s)" = "Local commit" ]
  [ "$(tail -1 "$DEST/README.md")" = "dirty" ]
}

@test "accepting a rewritten upstream drops the commits it dropped" {
  setup_audited
  publish dropped
  "$SCRIPT_PATH" "$URL"
  enable_audit
  echo local > "$DEST/local"
  git -C "$DEST" add local
  git -C "$DEST" commit -q -m "Local commit"
  git -C "$SEED" reset -q --hard HEAD~
  echo bad > "$SEED/bad"
  git -C "$SEED" add bad
  git -C "$SEED" commit -q -m "Rewrite"
  git -C "$SEED" push -q -f origin HEAD:main

  run "$SCRIPT_PATH" "$URL"
  [ "$status" -eq 5 ]
  run "$SCRIPT_PATH" "$URL"
  [ "$status" -eq 5 ]
  run "$SCRIPT_PATH" --accept "$URL"
  [ "$status" -eq 0 ]
  [ ! -e "$DEST/dropped" ]
  [ -f "$DEST/local" ]
  [ "$(git -C "$DEST" rev-parse HEAD~)" = "$(git -C "$SEED" rev-parse HEAD)" ]
}

@test "a renamed default branch is audited before it is followed" {
  setup_audited
  "$SCRIPT_PATH" "$URL"
  enable_audit
  publish bad
  git -C "$TEST_TEMP_DIR/upstream.git" branch -m main trunk
  git -C "$TEST_TEMP_DIR/upstream.git" symbolic-ref HEAD refs/heads/trunk
  run "$SCRIPT_PATH" "$URL"
  [ "$status" -eq 5 ]
  [ "$(git -C "$DEST" symbolic-ref --short HEAD)" = "main" ]
  [ ! -e "$DEST/bad" ]
  run "$SCRIPT_PATH" --accept "$URL"
  [ "$status" -eq 0 ]
  [ "$(git -C "$DEST" symbolic-ref --short HEAD)" = "trunk" ]
  [ -f "$DEST/bad" ]
}

@test "--update audits every checkout" {
  setup_audited
  "$SCRIPT_PATH" "$URL"
  enable_audit
  publish bad
  run "$SCRIPT_PATH" --update
  [ "$status" -eq 0 ]
  [[ "$output" =~ "Held: $DEST" ]] || false
  [ ! -e "$DEST/bad" ]
}

@test "--update leaves a topic branch where it is" {
  setup_audited
  "$SCRIPT_PATH" "$URL"
  enable_audit
  git -C "$DEST" switch -q -c topic
  publish good
  run "$SCRIPT_PATH" --update
  [ "$(git -C "$DEST" symbolic-ref --short HEAD)" = "topic" ]
}

@test "--update works with a relative root" {
  setup_audited
  "$SCRIPT_PATH" "$URL"
  enable_audit
  publish good
  cd "$HOME"
  run "$SCRIPT_PATH" --root src --update
  [ "$status" -eq 0 ]
  [ -f "$DEST/good" ]
}

@test "an audit setting git cannot read fails instead of passing" {
  setup_audited
  git config --global goget.audit "~nosuchuser/audit"
  run "$SCRIPT_PATH" "$URL"
  [ "$status" -eq 1 ]
  [ ! -e "$DEST" ]
}

@test "an audited fast-forward leaves unrelated uncommitted work alone" {
  setup_audited
  "$SCRIPT_PATH" "$URL"
  enable_audit
  echo dirty >> "$DEST/README.md"
  publish good
  run "$SCRIPT_PATH" "$URL"
  [ "$status" -eq 0 ]
  [ -f "$DEST/good" ]
  [ "$(tail -1 "$DEST/README.md")" = "dirty" ]
}

@test "an audited update skips a local commit merged upstream" {
  setup_audited
  "$SCRIPT_PATH" "$URL"
  enable_audit
  echo one > "$DEST/file"
  git -C "$DEST" add file
  git -C "$DEST" commit -q -m "Local commit"
  publish good
  git -C "$SEED" fetch -q "$DEST" main
  git -C "$SEED" cherry-pick FETCH_HEAD > /dev/null
  echo two > "$SEED/file"
  git -C "$SEED" commit -q -a -m "Change it again"
  git -C "$SEED" push -q origin HEAD:main
  run "$SCRIPT_PATH" "$URL"
  [ "$status" -eq 0 ]
  [ "$(git -C "$DEST" rev-parse HEAD)" = "$(git -C "$SEED" rev-parse HEAD)" ]
}

@test "a local commit survives an unrelated upstream history" {
  setup_audited
  "$SCRIPT_PATH" "$URL"
  enable_audit
  echo local > "$DEST/local"
  git -C "$DEST" add local
  git -C "$DEST" commit -q -m "Local commit"
  git -C "$SEED" checkout -q --orphan fresh
  git -C "$SEED" commit -q -m "Start over"
  git -C "$SEED" push -q -f origin HEAD:main
  git -C "$DEST" fetch -q
  run "$SCRIPT_PATH" "$URL"
  [ "$status" -eq 0 ]
  [ -f "$DEST/local" ]
  [ "$(git -C "$DEST" rev-parse HEAD~)" = "$(git -C "$SEED" rev-parse HEAD)" ]

  git -C "$DEST" reflog expire --expire=now --all
  git -C "$SEED" checkout -q --orphan again
  git -C "$SEED" commit -q -m "Start over again"
  git -C "$SEED" push -q -f origin HEAD:main
  git -C "$DEST" fetch -q
  git -C "$DEST" reflog expire --expire=now --all
  run "$SCRIPT_PATH" "$URL"
  [ "$status" -eq 4 ]
  [ -f "$DEST/local" ]
}

@test "a held clone follows a renamed default branch" {
  setup_audited
  enable_audit
  publish bad
  run "$SCRIPT_PATH" "$URL"
  [ "$status" -eq 5 ]
  git -C "$TEST_TEMP_DIR/upstream.git" branch -m main trunk
  git -C "$TEST_TEMP_DIR/upstream.git" symbolic-ref HEAD refs/heads/trunk
  run "$SCRIPT_PATH" "$URL"
  [ "$status" -eq 5 ]
  run "$SCRIPT_PATH" --accept "$URL"
  [ "$status" -eq 0 ]
  [ -f "$DEST/bad" ]
  [ "$(git -C "$DEST" status --short --branch)" = "## trunk...origin/trunk" ]
}

@test "a clone killed during its checkout is finished by the next run" {
  setup_audited
  enable_audit
  publish bad
  run "$SCRIPT_PATH" "$URL"
  [ "$status" -eq 5 ]
  git -C "$SEED" rm -q bad
  publish good
  echo partial > "$DEST/good"
  touch "$DEST/.git/index.lock"
  run "$SCRIPT_PATH" "$URL"
  [ "$status" -eq 0 ]
  [ -z "$(git -C "$DEST" status --porcelain)" ]
  [ "$(cat "$DEST/good")" = "good" ]
}

@test "a held clone checked out by hand keeps its work" {
  setup_audited
  enable_audit
  publish bad
  run "$SCRIPT_PATH" "$URL"
  [ "$status" -eq 5 ]
  git -C "$DEST" checkout -q HEAD -- .
  echo mine > "$DEST/README.md"
  git -C "$SEED" rm -q bad
  publish good
  run "$SCRIPT_PATH" "$URL"
  [ "$(cat "$DEST/README.md")" = "mine" ]
}
