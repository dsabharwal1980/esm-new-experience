# builds the ESM Agentic Workspace React app (then deploy.sh deploys it with the rest)
set -e
W=/workspace/Atlas/repo/esm-new-experience/workspace/force-app/main/default/uiBundles/esmAgenticWorkspace
cd $W
NODE_ENV=development npm ci --include=dev --no-audit --no-fund --loglevel=error > /tmp/npmW.log 2>&1 || { tail -20 /tmp/npmW.log; exit 1; }
NODE_ENV=production npm run build > /tmp/buildW.log 2>&1 || { tail -40 /tmp/buildW.log; rm -rf node_modules; exit 1; }
rm -rf node_modules ~/.npm/_cacache
echo "workspace app built"
