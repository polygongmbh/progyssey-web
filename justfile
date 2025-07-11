# Docker Stack Management for Progyssey
# Run `just --list` to see all available commands

STACK_NAME := "progyssey"
COMPOSE_FILE := "docker-stack.yml"
SERVICE_NAME := STACK_NAME + "_progyssey"

# Show available commands
default:
    @just --list

# Deploy the Docker stack (initializes swarm if needed)
deploy:
    #!/bin/bash
    set -e
    echo "Starting Docker Stack deployment for {{STACK_NAME}}..."
    
    # Check if Docker is running
    if ! docker info > /dev/null 2>&1; then
        echo "❌ Docker is not running. Please start Docker first."
        exit 1
    fi
    
    # Initialize Docker Swarm if not already initialized
    if ! docker info | grep -q "Swarm: active"; then
        echo "Initializing Docker Swarm..."
        docker swarm init
        echo "✅ Docker Swarm initialized successfully"
    else
        echo "✅ Docker Swarm is already active"
    fi

    # Validate environment
    echo "Validating environment..."
    if [ ! -f ".env" ]; then
        echo "⚠️  Warning: .env file not found"
    else
        echo "✅ .env file found"
    fi
    
    # Build the image
    echo "Building Docker image..."
    if docker compose build; then
        echo "✅ Docker image built successfully"
    else
        echo "❌ Docker build failed. Please check your Dockerfile and try again."
        exit 1
    fi

    # Verify image exists
    if docker image inspect progyssey-progyssey:latest > /dev/null 2>&1; then
        echo "✅ Image progyssey-progyssey:latest verified"
    else
        echo "❌ Image not found after build. Something went wrong."
        exit 1
    fi
    
    # Deploy the stack
    echo "Deploying stack: {{STACK_NAME}}..."
    docker stack deploy -c {{COMPOSE_FILE}} {{STACK_NAME}}
    
    # Wait for services to be ready
    echo "Waiting for services to start..."
    sleep 15
    
    # Check deployment success
    echo "Checking deployment status..."
    REPLICAS=$(docker stack services {{STACK_NAME}} --format '{{{{.Replicas}}' | head -1)
    if [[ "$REPLICAS" == "0/"* ]]; then
        echo "⚠️  Warning: Service appears to be failing to start"
        echo "Running diagnostics..."
        just diagnose
        echo ""
        echo "🔧 Try these commands to troubleshoot:"
        echo "  - just logs-recent    # Check recent logs"
        echo "  - just tasks          # See task failures"
        echo "  - just rebuild        # Force clean rebuild"
    else
        echo "✅ Services appear to be running"
        echo "Stack status:"
        docker stack services {{STACK_NAME}}
        echo ""
        echo "Application should be available at: http://localhost:3002"
        echo "Health check: http://localhost:3002/health"
    fi
    
    echo ""
    echo "Useful commands:"
    echo "  - Check services: just status"
    echo "  - View logs: just logs"
    echo "  - Diagnose issues: just diagnose"
    echo "  - Remove stack: just stop"

# Start the stack (alias for deploy)
start: deploy

# Stop the Docker stack
stop:
    #!/bin/bash
    echo "🛑 Stopping {{STACK_NAME}} stack..."
    docker stack rm {{STACK_NAME}}
    echo "✅ Stack stopped"

# Restart the Docker stack
restart:
    #!/bin/bash
    echo "Restarting {{STACK_NAME}} stack..."
    docker stack rm {{STACK_NAME}}
    echo "Waiting for cleanup..."
    sleep 10
    just deploy

# Show stack services status
status:
    #!/bin/bash
    echo "Stack status:"
    docker stack services {{STACK_NAME}} 2>/dev/null || echo "Stack is not running"

# Follow service logs
logs:
    #!/bin/bash
    echo "Service logs:"
    docker service logs {{STACK_NAME}}_progyssey --follow

# Show stack services with detailed info
ps:
    #!/bin/bash
    echo "Detailed stack services:"
    docker stack ps {{STACK_NAME}} 2>/dev/null || echo "Stack is not running"

# Remove all unused Docker resources
cleanup:
    #!/bin/bash
    echo "Cleaning up unused Docker resources..."
    docker system prune -f
    docker volume prune -f
    echo "✅ Cleanup completed"

# Check if Docker and Swarm are ready
check:
    #!/bin/bash
    echo "Checking Docker environment..."
    
    # Check if Docker is running
    if ! docker info > /dev/null 2>&1; then
        echo "❌ Docker is not running"
        exit 1
    else
        echo "✅ Docker is running"
    fi
    
    # Check if Swarm is active
    if docker info | grep -q "Swarm: active"; then
        echo "✅ Docker Swarm is active"
    else
        echo "⚠️  Docker Swarm is not initialized"
    fi
    
    # Check if stack is running
    docker stack services {{STACK_NAME}}
    if docker stack services progyssey --format '{{{{.Replicas}}' | grep -vq 0
    then echo "✅ Stack {{STACK_NAME}} is running"
    else echo "⚠️  Stack {{STACK_NAME}} is not running"
    fi
