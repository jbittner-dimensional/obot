# GitHub Enterprise Support Implementation
**Updated: April 15, 2026**

## Overview

Obot has **three separate GitHub integration systems**, each serving a different purpose. This document covers implementation status and usage for GitHub Enterprise Server.

---

## The Three GitHub Integration Systems

### 1. MCP Catalog Loading - ✅ COMPLETE (Already Works!)

**Purpose**: Load MCP server definitions FROM GitHub Enterprise repositories

**Status**: ✅ Already implemented and working (no changes needed)

**Location**: `pkg/controller/handlers/mcpcatalog/github.go`

**How It Works**:
- Automatically detects GitHub Enterprise URLs (any host containing "github")
- Constructs correct API endpoints: `https://{host}/api/v3/repos/{org}/{repo}`
- Supports authentication via `GITHUB_AUTH_TOKEN` environment variable for private repos
- Works seamlessly with both public GitHub and enterprise instances

**Usage**:
```bash
# When starting Obot, optionally provide a GitHub token for private repos:
docker run -e GITHUB_AUTH_TOKEN=ghp_yourtoken ...

# In Obot UI, add a catalog using your enterprise URL:
# Admin → MCP Server Catalogs → Add Catalog
# Source URL: https://github.enterprise.com/your-org/mcp-servers
```

**Key Code**: Lines 27-50 in `github.go` auto-detect enterprise URLs and adjust API endpoints

---

### 2. Auth Provider (User Login to Obot) - ✅ COMPLETE

**Purpose**: Allow users to log into Obot using GitHub Enterprise credentials

**Status**: ✅ Implemented and tested

**Implementation**:
- **Obot repo** (commit `5b8685a4`): Added documentation and backend support
- **Tools repo** (local changes): Added `OBOT_GITHUB_AUTH_PROVIDER_ENTERPRISE_URL` parameter

**Files Modified in Tools Repository**:
- `github-auth-provider/tool.gpt` - Added enterprise URL parameter metadata
- `github-auth-provider/main.go` - Added `GitHubEnterpriseURL` field and URL configuration
- `github-auth-provider/pkg/profile/profile.go` - Added `SetGitHubBaseURL()` function

**Usage**:
```bash
# In Obot UI:
# Admin → Auth Providers → GitHub → Configure
# Set "GitHub Enterprise URL" to: https://github.enterprise.com
```

**Testing**: ✅ Verified on December 20, 2024
- UI field renders correctly
- OAuth redirect works with enterprise URL
- Successfully authenticates users

---

### 3. OAuth Apps (MCP Servers → GitHub Authentication) - ⚠️ ADVANCED FEATURE

**Purpose**: Enable automatic OAuth flow for MCP servers to authenticate to GitHub on behalf of users

**Status**:
- ✅ Backend API complete (commit `5b8685a4`)
- ❌ Admin UI not implemented
- ⚠️ **This is a future/advanced feature - not needed for basic GitHub Enterprise support**

**When You Need This**:
- You want users to click "Connect to GitHub Enterprise" and automatically OAuth (no manual PAT entry)
- You're building a polished, enterprise-grade experience
- You want to support multiple enterprise identity providers (GitHub, PingFederate, etc.)

**When You DON'T Need This**:
- Users can manually provide GitHub Enterprise PATs when adding MCP servers
- This is the simpler, straightforward approach for getting started
- Most organizations are fine with users managing their own credentials

**Current Workaround** (if needed):
```bash
# Create OAuth App via API:
curl -X POST http://localhost:8080/api/oauth-apps \
  -H "Content-Type: application/json" \
  -d '{
    "type": "github",
    "alias": "github-enterprise",
    "clientID": "your-client-id",
    "clientSecret": "your-client-secret",
    "githubEnterpriseURL": "https://github.enterprise.com"
  }'
```

**Future Work**:
- Build admin UI at `/admin/oauth-apps` for managing OAuth Apps
- Add support for PingFederate and other enterprise identity providers
- Enable dynamic OAuth configuration for all enterprise services

**Implementation Details**:
- Field: `GitHubEnterpriseURL` in `apiclient/types/oauthapp.go:50`
- Server logic: `pkg/gateway/server/oauth_apps.go` (lines 451-462, 604-609)
- URL construction: `pkg/gateway/types/oauthapps.go` (lines 91-115)
- Credential injection: `GPTSCRIPT_GITHUB_ENTERPRISE_URL` passed to tools

---

## Summary: What Works Today

### ✅ Ready to Use Now:

1. **Load MCP catalogs from GitHub Enterprise**
   - Just use your enterprise URL in the catalog source
   - Set `GITHUB_AUTH_TOKEN` if repos are private
   - No additional configuration needed

2. **User login via GitHub Enterprise**
   - Configure in Admin → Auth Providers
   - Users can authenticate with enterprise credentials

3. **MCP servers with manual credentials**
   - Users provide their own GitHub Enterprise PATs
   - Simple and straightforward

### ⚠️ Future Enhancement (Optional):

- **OAuth Apps UI**: Build admin interface for dynamic OAuth configuration
- **Additional providers**: PingFederate, Okta, etc.
- **Automatic credential flow**: Users click "Connect" instead of entering PATs

---

## Container Build and Deployment

### Built Container with GitHub Enterprise Support

**Container**: `ghcr.io/jbittner-dimensional/obot:github-enterprise-test`
- **Visibility**: Public (anyone can pull without auth)
- **Latest Digest**: `sha256:ea708f74f63a0a58319e78bceea6126b9e876fd936202d413e4f2418e562dff7`
- **Includes**: All GitHub Enterprise changes from tools and obot repos, plus custom CA cert support for MCP containers

### Pre-Build: Syncing with Upstream

Before building, sync both repos with upstream to pick up latest changes:

**Obot repo** (`/home/bits/projects/obot`):
```bash
cd /home/bits/projects/obot
git fetch origin main
git rebase origin/main
# Your single commit "feat: add GitHub Enterprise Server support" should replay cleanly
```

**Tools repo** (`/home/bits/projects/tools`):
```bash
cd /home/bits/projects/tools
git stash                # Stash your uncommitted GitHub Enterprise changes
git pull origin main     # Pull latest upstream
git stash pop            # Re-apply your changes
# If there's a conflict in tool.gpt (likely at the end of optionalEnvVars),
# keep BOTH entries — upstream's and yours (OBOT_GITHUB_AUTH_PROVIDER_ENTERPRISE_URL)
```

**Files with local changes in tools repo** (not committed, intentionally):
- `github-auth-provider/main.go` — adds `GitHubEnterpriseURL` option and URL config
- `github-auth-provider/pkg/profile/profile.go` — adds `SetGitHubBaseURL()` function
- `github-auth-provider/tool.gpt` — adds enterprise URL parameter (conflicts likely here on merge)

### Build Process:

1. **Ensure Docker Desktop is running** (WSL2 integration required)

2. **GHCR Auth Note**: The Dockerfile pulls `ghcr.io/obot-platform/tools/providers:latest`.
   This image is public but **will fail to pull if you are logged into GHCR with your personal token**.
   If the build fails with "denied" on the provider image:
   ```bash
   docker logout ghcr.io   # Log out first
   # Then run the build — it will pull the provider image anonymously
   ```

3. **Build tools container**:
   ```bash
   cd /home/bits/projects/tools
   docker build -t local-obot-tools:latest --target tools .
   ```

4. **Build Obot container**:
   ```bash
   cd /home/bits/projects/obot
   docker build -t local-obot:latest \
     --build-arg TOOLS_IMAGE=local-obot-tools:latest \
     .
   ```

5. **Log in to GHCR for push** (requires a **classic** PAT with `repo` and `write:packages` scopes):
   ```bash
   # Create a classic PAT at https://github.com/settings/tokens
   # Must be "Tokens (classic)" — fine-grained tokens do NOT work with ghcr.io
   # Select scopes: repo, write:packages
   #
   # NOTE: Piping the token via echo/--password-stdin may fail from non-TTY contexts.
   # Use the interactive login instead:
   docker login ghcr.io -u jbittner-dimensional
   # Paste your PAT when prompted for the password.
   ```

6. **Tag and push**:
   ```bash
   docker tag local-obot:latest ghcr.io/jbittner-dimensional/obot:github-enterprise-test
   docker push ghcr.io/jbittner-dimensional/obot:github-enterprise-test
   ```

7. **Delete your PAT** after pushing (go to https://github.com/settings/tokens)

### Run Container:

With Docker support (for containerized MCP servers):
```bash
docker run -d --name obot \
  -p 8080:8080 \
  -e OBOT_SERVER_ENABLE_AUTHENTICATION=true \
  -e OBOT_SERVER_HOSTNAME=localhost:8080 \
  -e GITHUB_AUTH_TOKEN=ghp_yourtoken \
  -v /var/run/docker.sock:/var/run/docker.sock \
  -v obot-data:/data \
  ghcr.io/jbittner-dimensional/obot:github-enterprise-test
```

With Docker support + custom CA cert (for air-gapped networks with custom TLS):
```bash
docker run -d --name obot \
  -p 8080:8080 \
  -e OBOT_SERVER_ENABLE_AUTHENTICATION=true \
  -e OBOT_SERVER_HOSTNAME=https://your-custom-hostname \
  -e OBOT_SERVER_MCPCACERT_FILE=/etc/ssl/certs/obot-ca-bundle.crt \
  -e GITHUB_AUTH_TOKEN=ghp_yourtoken \
  -v /path/to/your/ca-bundle.crt:/etc/ssl/certs/obot-ca-bundle.crt:ro \
  -v /var/run/docker.sock:/var/run/docker.sock \
  -v obot-data:/data \
  ghcr.io/jbittner-dimensional/obot:github-enterprise-test
```
This mounts your CA cert into the Obot container. Obot then automatically bind-mounts it into every MCP container it spins up and sets `SSL_CERT_FILE`, `REQUESTS_CA_BUNDLE`, and `NODE_EXTRA_CA_CERTS` so Go, Python, and Node.js runtimes all trust it.

Without Docker support:
```bash
docker run -d --name obot \
  -p 8080:8080 \
  -e OBOT_SERVER_ENABLE_AUTHENTICATION=true \
  -e OBOT_SERVER_HOSTNAME=localhost:8080 \
  -e GITHUB_AUTH_TOKEN=ghp_yourtoken \
  -e OBOT_DOCKER=false \
  -v obot-data:/data \
  ghcr.io/jbittner-dimensional/obot:github-enterprise-test
```

---

## Development Setup

### Local Development with Enterprise Changes:

```bash
cd /home/bits/projects/tools && make build

# Start Obot with local tools
cd /home/bits/projects/obot
export GPTSCRIPT_TOOL_REMAP='github.com/obot-platform/tools=/home/bits/projects/tools'
export OBOT_SERVER_ENABLE_AUTHENTICATION=true
export GITHUB_AUTH_TOKEN=ghp_yourtoken
make dev
```

**Critical**: Always run `make build` in tools repo before using `GPTSCRIPT_TOOL_REMAP`

---

## Key Files Reference

### Catalog Loading:
- `pkg/controller/handlers/mcpcatalog/github.go` - Auto-detects enterprise, uses correct API endpoints

### Auth Provider:
- `github.com/obot-platform/tools/github-auth-provider/tool.gpt` - Parameter metadata
- `github.com/obot-platform/tools/github-auth-provider/main.go` - Enterprise URL handling
- `github.com/obot-platform/tools/github-auth-provider/pkg/profile/profile.go` - API base URL setter

### OAuth Apps (Backend only):
- `apiclient/types/oauthapp.go:50` - GitHubEnterpriseURL field
- `pkg/gateway/server/oauth_apps.go` - OAuth flow with enterprise URL
- `pkg/gateway/types/oauthapps.go` - URL construction logic
- `docs/docs/configuration/auth-providers.md` - Documentation

---

## Related Commits

- **obot repo** — `feat/github-enterprise-support` branch, single commit: "feat: add GitHub Enterprise Server support"
  - Added OAuth Apps backend support
  - Updated catalog handler for enterprise
  - Added documentation
  - Followed GitLab enterprise pattern
  - Rebased onto latest `origin/main` on April 15, 2026

- **Tools repo** — uncommitted local changes at `/home/bits/projects/tools/`
  - "feat: add GitHub Enterprise Server support to GitHub auth provider"
  - Added enterprise URL parameter
  - Implemented URL configuration logic
  - These are intentionally NOT committed (we don't have push access to upstream tools repo)

---

## Branch Status

- **obot repo**: `feat/github-enterprise-support` branch (1 commit ahead of main, rebased regularly)
- **tools repo**: 3 files modified locally at `/home/bits/projects/tools/` (never committed — changes baked into container at build time)

---

## Next Steps

1. ✅ Catalog loading - Working out of the box
2. ✅ Auth provider - Complete and tested
3. ⏸️ OAuth Apps UI - Future enhancement (not urgent)
4. 🔮 PingFederate support - When OAuth Apps UI is built
