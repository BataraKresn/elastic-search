#!/bin/bash

# 📚 QUICK REFERENCE GUIDE
# Fast access to common operations

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

show_menu() {
    echo -e "${BLUE}📚 Elasticsearch Quick Reference${NC}"
    echo -e "${BLUE}===============================${NC}"
    echo ""
    echo -e "${CYAN}🚀 SETUP & DEPLOYMENT:${NC}"
    echo -e "  ${YELLOW}new${NC}     - New server setup (automated)"
    echo -e "  ${YELLOW}certs${NC}   - Generate SSL certificates"
    echo -e "  ${YELLOW}s3${NC}      - Setup S3 credentials"
    echo -e "  ${YELLOW}ilm${NC}     - Apply ILM policies"
    echo ""
    echo -e "${CYAN}📊 MONITORING:${NC}"
    echo -e "  ${YELLOW}health${NC}  - Daily health check"
    echo -e "  ${YELLOW}nodes${NC}   - Node status details"
    echo -e "  ${YELLOW}monitor${NC} - Resource monitoring"
    echo ""
    echo -e "${CYAN}💾 BACKUP & RESTORE:${NC}"
    echo -e "  ${YELLOW}backup${NC}  - Manual backup"
    echo -e "  ${YELLOW}restore${NC} - Restore from S3"
    echo -e "  ${YELLOW}snapshots${NC} - List all snapshots"
    echo ""
    echo -e "${CYAN}🔧 MAINTENANCE:${NC}"
    echo -e "  ${YELLOW}optimize${NC} - Cluster optimization"
    echo -e "  ${YELLOW}fix${NC}     - Fix coordinator issues"
    echo -e "  ${YELLOW}logs${NC}    - Show container logs"
    echo ""
    echo -e "${CYAN}📖 DOCUMENTATION:${NC}"
    echo -e "  ${YELLOW}docs${NC}    - Show full documentation"
    echo -e "  ${YELLOW}help${NC}    - Show this menu"
    echo ""
    echo -e "${CYAN}🌐 QUICK INFO:${NC}"
    curl -s -u elastic:K4a8ep8sMJMu4YxD -X GET "http://100.105.46.41:9200/_cluster/health" | jq -r '"   Status: " + .status + " | Nodes: " + (.number_of_nodes|tostring) + " | Shards: " + (.active_shards_percent_as_number|tostring) + "%"' 2>/dev/null || echo -e "   ${YELLOW}Cluster status: checking...${NC}"
    echo ""
}

case "${1:-help}" in
    "new")
        echo -e "${GREEN}🚀 Running new server setup...${NC}"
        ./new-server-setup.sh
        ;;
    "certs")
        echo -e "${GREEN}🔐 Generating SSL certificates...${NC}"
        ./scripts/generate-certs.sh
        ;;
    "s3")
        echo -e "${GREEN}🔑 Setting up S3 credentials...${NC}"
        ./scripts/setup-passwords.sh
        ;;
    "ilm")
        echo -e "${GREEN}📋 Applying ILM policies...${NC}"
        ./scripts/apply-ilm-policy.sh
        ;;
    "health")
        ./scripts/daily-health-check.sh
        ;;
    "nodes")
        ./scripts/node-status.sh
        ;;
    "monitor")
        ./scripts/monitor.sh
        ;;
    "backup")
        echo -e "${GREEN}💾 Creating manual backup...${NC}"
        ./scripts/backup.sh
        ;;
    "restore")
        echo -e "${GREEN}🔄 Starting restore from S3...${NC}"
        ./scripts/restore-from-s3-source4.sh
        ;;
    "snapshots")
        echo -e "${GREEN}📦 Listing all snapshots...${NC}"
        curl -u elastic:K4a8ep8sMJMu4YxD -X GET "http://100.105.46.41:9200/_snapshot/elastic-master/_all" | jq '.snapshots[] | {name: .snapshot, state: .state, date: .end_time}'
        ;;
    "optimize")
        echo -e "${GREEN}⚡ Optimizing cluster...${NC}"
        ./scripts/optimize-cluster.sh
        ;;
    "fix")
        echo -e "${GREEN}🔧 Fixing coordinator issues...${NC}"
        ./scripts/fix-escoord.sh
        ;;
    "logs")
        echo -e "${GREEN}📋 Container logs:${NC}"
        echo ""
        echo -e "${CYAN}Select container:${NC}"
        echo -e "  1) es-master"
        echo -e "  2) es-data01"  
        echo -e "  3) es-data02"
        echo -e "  4) es-coord"
        echo -e "  5) All containers"
        echo ""
        read -p "Choice (1-5): " choice
        case $choice in
            1) docker logs -f es-master ;;
            2) docker logs -f es-data01 ;;
            3) docker logs -f es-data02 ;;
            4) docker logs -f es-coord ;;
            5) docker-compose logs -f ;;
            *) echo "Invalid choice" ;;
        esac
        ;;
    "docs")
        echo -e "${GREEN}📖 Opening documentation...${NC}"
        if command -v less &> /dev/null; then
            less SCRIPTS-DOCUMENTATION.md
        else
            cat SCRIPTS-DOCUMENTATION.md
        fi
        ;;
    "help"|*)
        show_menu
        ;;
esac