---
title: update feed publishing by SSH push
author: Blackshrub
date: 2026-12-11
branch: update-feed
id: l-509d14e5
scope: repo
status: active
src: agent
---

Releases reach the update feed by SSH, not by an HTTPS upload. Pulling a package run's artifact from GitHub to the server took 45 minutes for 358 MB (one timeout), so the church PC pushes instead: publish-feed.sh sends the release folder as a tar stream to the feed user of the feed host on port 2222, and the key's forced command (feed-receive.sh, installed on the server as /usr/local/sbin/the feed user-receive) checks and publishes it. An HTTPS upload on the public vhost was ruled out: it needs a WAF-off upload route on the edge and a helper service to run the publish, and gives no exit code. The receiver accepts only plain files with plain names (no folders, no links), refuses a package that differs from the published one (packages are cached for a year as immutable), and renames packages before the feed index. Windows PowerShell 5.1 corrupts binary data piped between two programs, so on the PC the pipe has to run in cmd /c or bash. Testing the feed from the server itself: traffic to the public IP from the host skips the edge NAT and reaches Angie directly, so checks run in a temporary network namespace.
