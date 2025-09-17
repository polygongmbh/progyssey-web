# Progyssey Docker Compose Management
# Usage: just <command>

# Default recipe - shows available commands
default:
    @just --list

# Variables
project_name := "progyssey"
container_name := "progyssey-web"
health_url := "http://localhost:3002/health"
compose_file := "docker-compose.yml"

# Start services
start:
    @echo "Starting {{project_name}} services..."
    docker compose up -d
    @echo "✅ Services started"
    @echo "⏳ Waiting for health check..."
    @sleep 5
    @just health

# Stop services
stop:
    @echo "🛑 Stopping {{project_name}} services..."
    docker compose down
    @echo "✅ Services stopped"

# Restart services
restart:
    @echo "🔄 Restarting {{project_name}} services..."
    @just stop
    @sleep 2
    @just start

# Check health status
health:
    @echo "🏥 Checking health status..."
    @echo "📊 Container status:"
    @docker ps -a | grep {{container_name}} || echo "No container found"
    @echo ""
    @if docker ps --format "table {{{{.Names}}}}" | grep -q "{{container_name}}"; then \
        echo "✅ Container is running"; \
        echo "🔍 Testing health endpoint..."; \
        if curl -s -f "{{health_url}}" > /dev/null 2>&1; then \
            echo "✅ Health check passed"; \
            curl -s "{{health_url}}" | jq '.' 2>/dev/null || curl -s "{{health_url}}"; \
        else \
            echo "❌ Health check failed - application not responding"; \
            echo "📋 Recent logs:"; \
            docker compose logs --tail=10; \
            exit 1; \
        fi; \
    else \
        echo "❌ Container {{container_name}} is not running"; \
        echo "📋 Container status and logs:"; \
        docker ps -a | grep {{container_name}}; \
        echo "📋 Recent logs:"; \
        docker compose logs --tail=10; \
        exit 1; \
    fi

# Show service status
status:
    @echo "📊 Service Status:"
    @docker compose ps
    @echo ""
    @echo "📈 Container Stats:"
    @docker stats {{container_name}} --no-stream --format "table {{{{.Container}}}}\t{{{{.CPUPerc}}}}\t{{{{.MemUsage}}}}\t{{{{.NetIO}}}}" 2>/dev/null || echo "Container not running"

# View logs
logs *args="":
    @echo "📋 Viewing logs for {{project_name}}..."
    docker compose logs {{args}}

# Follow logs in real-time
logs-follow:
    @echo "📋 Following logs for {{project_name}} (Ctrl+C to stop)..."
    docker compose logs -f

# View last 50 log lines
logs-tail:
    @echo "📋 Last 50 log lines for {{project_name}}..."
    docker compose logs --tail=50

# Debug container issues
debug:
    @echo "🔍 Debugging container issues..."
    @echo "=== Container Status ==="
    @docker ps -a | grep {{container_name}} || echo "No containers found"
    @echo ""
    @echo "=== Recent Logs ==="
    @docker compose logs --tail=20
    @echo ""
    @echo "=== Container Inspect ==="
    @docker inspect {{container_name}} --format='{{{{.State.Status}}}} - {{{{.State.ExitCode}}}} - {{{{.State.Error}}}}' 2>/dev/null || echo "Container not found"

# Build services
build:
    @echo "🔨 Building {{project_name}} services..."
    docker compose build
    @echo "✅ Build completed"

# Build and start (fresh deployment)
deploy:
    @echo "Deploying {{project_name}}..."
    @just fix-networks
    @just build
    @just restart
    @echo "✅ Deployment completed"


# Clean up - remove containers, networks, and volumes
clean:
    @echo "🧹 Cleaning up {{project_name}}..."
    docker compose down -v --remove-orphans
    @echo "✅ Cleanup completed"

# Remove project images only
clean-images:
    @echo "🧹 Removing {{project_name}} images..."
    docker compose down --remove-orphans
    docker images | grep "{{project_name}}" | awk '{print $3}' | xargs -r docker rmi -f 2>/dev/null || true
    @echo "✅ Project images removed"

# Remove everything including images
clean-all:
    @echo "🧹 Deep cleaning {{project_name}}..."
    docker compose down -v --remove-orphans --rmi all
    @echo "✅ Deep cleanup completed"

# Prune Docker system (remove unused containers, networks, images)
prune:
    @echo "🧹 Pruning Docker system..."
    docker system prune -f
    @echo "✅ Docker system pruned"

# Prune everything including volumes
prune-all:
    @echo "🧹 Pruning Docker system (including volumes)..."
    docker system prune -a -f --volumes
    @echo "✅ Complete Docker system prune completed"

# Show container resource usage
# Show container resource usage
stats:
    @echo "📊 Real-time container stats (Ctrl+C to stop)..."
    @docker stats $(docker ps --format "{{{{.Names}}}}" | grep {{container_name}}) 2>/dev/null || echo "Container not running"
# Show Docker networks
networks:
    @echo "🌐 Docker Networks:"
    @docker network ls
    @echo ""
    @echo "🔍 Project-related networks:"
    @docker network ls | grep {{project_name}} || echo "No project networks found"

# Fix network conflicts
fix-networks:
    @echo "🔧 Fixing network conflicts..."
    @echo "Stopping any running containers..."
    @docker compose down --remove-orphans 2>/dev/null || true
    @echo "Removing conflicting networks..."
    @docker network rm {{project_name}}_default 2>/dev/null || true
    @docker network prune -f
    @echo "✅ Network conflicts resolved"
