#!/bin/bash

# 🚨 OBSOLETE SCRIPT - USE daily-health-check.sh INSTEAD  
# This script is deprecated and checks for old configuration format
#
# Use instead: ./scripts/daily-health-check.sh

echo "❌ This script is OBSOLETE!"
echo ""  
echo "🏥 Use the new health check script instead:"
echo "   ./scripts/daily-health-check.sh"
echo ""
echo "Or use the interactive helper:"
echo "   ./es-helper.sh health"
echo ""
exit 1

# OLD VERIFICATION CODE (DEPRECATED):
echo "🔍 Elasticsearch SSL Configuration Verification"  
echo "=============================================="
echo ""

# Check certificate files
echo "📋 Certificate Files:"
echo "   elastic-certificates.p12: $(test -f config/elastic-certificates.p12 && echo "✅ EXISTS ($(stat -c%s config/elastic-certificates.p12) bytes)" || echo "❌ MISSING")"
echo "   ca/ca.crt: $(test -f config/ca/ca.crt && echo "✅ EXISTS" || echo "❌ MISSING")"
echo "   es-master certificates: $(test -f config/es-master/es-master.crt && echo "✅ EXISTS" || echo "❌ MISSING")"
echo ""

# Check elasticsearch.yml SSL config
echo "📋 Elasticsearch Configuration:"
grep -q "xpack.security.enabled: true" config/elasticsearch.yml && echo "   ✅ Security enabled" || echo "   ❌ Security disabled"
grep -q "xpack.security.transport.ssl.enabled: true" config/elasticsearch.yml && echo "   ✅ Transport SSL enabled" || echo "   ❌ Transport SSL disabled"
grep -q "xpack.security.http.ssl.enabled: true" config/elasticsearch.yml && echo "   ✅ HTTP SSL enabled" || echo "   ❌ HTTP SSL disabled"
echo ""

# Check docker-compose.yml certificate mounts
echo "📋 Docker Compose Configuration:"
grep -q "elastic-certificates.p12:/usr/share/elasticsearch/config/elastic-certificates.p12" docker-compose.yml && echo "   ✅ Certificate volumes mounted" || echo "   ❌ Certificate volumes not mounted"
echo ""

# Check .env file
echo "📋 Environment Variables:"
test -f .env && echo "   ✅ .env file exists" || echo "   ❌ .env file missing"
grep -q "ELASTIC_PASSWORD=" .env && echo "   ✅ ELASTIC_PASSWORD set" || echo "   ❌ ELASTIC_PASSWORD missing"
echo ""

echo "🚀 Ready to deploy with SSL!"
echo ""
echo "📋 Deployment Commands:"
echo "   1. docker-compose down"
echo "   2. docker-compose up -d"
echo "   3. ./scripts/setup-passwords.sh"
echo ""
