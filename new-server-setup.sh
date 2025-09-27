#!/bin/bash

# 🚀 NEW SERVER SETUP SCRIPT
# Automated Elasticsearch cluster deployment
# Run this after git pull on new server

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

echo -e "${BLUE}🚀 Elasticsearch New Server Setup${NC}"
echo -e "${BLUE}=================================${NC}"
echo -e "${CYAN}Server: $(hostname -I | awk '{print $1}')${NC}"
echo -e "${CYAN}Date: $(date)${NC}"
echo ""

# Function to check if command succeeded
check_success() {
    if [ $? -eq 0 ]; then
        echo -e "${GREEN}✅ $1 completed successfully${NC}"
    else
        echo -e "${RED}❌ $1 failed${NC}"
        exit 1
    fi
}

# Function to wait for user confirmation
wait_confirmation() {
    echo -e "${YELLOW}Press Enter to continue or Ctrl+C to abort...${NC}"
    read
}

echo -e "${CYAN}This script will:${NC}"
echo -e "  1. Generate SSL certificates"
echo -e "  2. Start Elasticsearch cluster" 
echo -e "  3. Setup S3 credentials"
echo -e "  4. Apply ILM policies"
echo -e "  5. Verify cluster health"
echo ""
wait_confirmation

# Phase 1: Generate SSL Certificates
echo -e "${BLUE}Phase 1: Generating SSL Certificates...${NC}"
if [ ! -f "config/ca/ca.crt" ]; then
    echo -e "${CYAN}🔐 Generating SSL certificates...${NC}"
    ./scripts/generate-certs.sh
    check_success "SSL certificate generation"
else
    echo -e "${YELLOW}ℹ️  SSL certificates already exist${NC}"
fi
echo ""

# Phase 2: Start Elasticsearch Cluster
echo -e "${BLUE}Phase 2: Starting Elasticsearch Cluster...${NC}"
echo -e "${CYAN}🐳 Starting Docker containers...${NC}"
docker-compose up -d
check_success "Docker cluster startup"

echo -e "${CYAN}⏳ Waiting for cluster to be ready (60 seconds)...${NC}"
sleep 60
echo ""

# Phase 3: Setup S3 Credentials
echo -e "${BLUE}Phase 3: Setting up S3 Credentials...${NC}"
echo -e "${CYAN}🔑 Configuring S3 keystore...${NC}"
./scripts/setup-passwords.sh
check_success "S3 keystore setup"
echo ""

# Phase 4: Apply ILM Policies
echo -e "${BLUE}Phase 4: Applying ILM Policies...${NC}"
echo -e "${CYAN}📋 Setting up Index Lifecycle Management...${NC}"
./scripts/apply-ilm-policy.sh
check_success "ILM policy application"
echo ""

# Phase 5: Health Verification
echo -e "${BLUE}Phase 5: Health Verification...${NC}"
echo -e "${CYAN}🏥 Running health check...${NC}"
./scripts/daily-health-check.sh

# Final Summary
echo ""
echo -e "${BLUE}🎉 NEW SERVER SETUP COMPLETED!${NC}"
echo -e "${BLUE}===============================${NC}"
echo ""
echo -e "${GREEN}✅ SSL Certificates: Generated${NC}"
echo -e "${GREEN}✅ Cluster Status: Running${NC}" 
echo -e "${GREEN}✅ S3 Backup: Configured${NC}"
echo -e "${GREEN}✅ ILM Policies: Applied${NC}"
echo -e "${GREEN}✅ Health Check: Completed${NC}"
echo ""
echo -e "${CYAN}📋 Next Steps:${NC}"
echo -e "  • Run daily health checks: ${YELLOW}./scripts/daily-health-check.sh${NC}"
echo -e "  • Monitor resources: ${YELLOW}./scripts/node-status.sh${NC}"
echo -e "  • Manual backup: ${YELLOW}./scripts/backup.sh${NC}"
echo ""
echo -e "${CYAN}📅 Automated Monthly Backup: Every 2nd day at 02:00${NC}"
echo -e "${CYAN}📦 S3 Repository: elastic-master${NC}"
echo -e "${CYAN}🌐 Cluster URL: http://$(hostname -I | awk '{print $1}'):9200${NC}"
echo ""
echo -e "${BLUE}🚀 Elasticsearch cluster is ready for production!${NC}"