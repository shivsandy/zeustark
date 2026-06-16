# Contributing to ZeusTark

Thank you for considering contributing to ZeusTark! We welcome contributions from everyone. Below are the guidelines to help you get started.

## 📋 Table of Contents

- [Code of Conduct](#code-of-conduct)
- [Getting Started](#getting-started)
- [Development Workflow](#development-workflow)
- [Pull Request Guidelines](#pull-request-guidelines)
- [Code Style](#code-style)
- [Testing](#testing)
- [Security](#security)

## Code of Conduct

By participating in this project, you agree to:
- Be respectful and inclusive
- Focus on what's best for the community
- Show empathy towards other community members
- Accept constructive criticism gracefully

## Getting Started

### Prerequisites

- Python 3.11+
- Docker & Docker Compose
- AWS CLI (for cloud deployment)
- Node.js 18+ (for frontend development)

### Local Development Setup

```bash
# Clone the repository
git clone https://github.com/<your-username>/zeustark.git
cd zeustark

# Create environment file
cp .env.example .env

# Edit .env with your configuration
nano .env

# Start local development environment
docker-compose -f docker-compose.dev.yml up -d

# Run tests
python -m pytest tests/ -v
```

## Development Workflow

1. **Fork the repository**
2. **Create a feature branch** from `main`
   ```bash
   git checkout -b feature/your-feature-name
   ```
3. **Make your changes** following our code style
4. **Write/update tests** for your changes
5. **Run the test suite** to ensure nothing breaks
6. **Commit your changes** using conventional commits
7. **Push to your fork** and submit a PR

## Pull Request Guidelines

### Commit Messages

Use [Conventional Commits](https://www.conventionalcommits.org/):

```
feat: add new AI tool generator
fix: resolve OpenRouter key rotation race condition
docs: update deployment guide
chore: bump dependency versions
refactor: optimize SEO engine page generation
security: add input sanitization to tool endpoints
```

### PR Requirements

- [ ] Code follows project style guidelines
- [ ] Tests added/updated and passing
- [ ] Documentation updated (if applicable)
- [ ] No new security vulnerabilities introduced
- [ ] Changes are backward compatible
- [ ] Commit messages are clear and descriptive

### PR Description Template

```markdown
## Description
Brief description of changes

## Type of Change
- [ ] Bug fix
- [ ] New feature
- [ ] Breaking change
- [ ] Documentation update

## How Has This Been Tested?
- [ ] Unit tests
- [ ] Integration tests
- [ ] Manual testing

## Checklist
- [ ] My code follows the style guidelines
- [ ] I have performed a self-review
- [ ] I have commented complex code
- [ ] I have updated the documentation
- [ ] My changes generate no new warnings
- [ ] I have added tests that prove my fix/feature works
```

## Code Style

### Python

- Follow [PEP 8](https://www.python.org/dev/peps/pep-0008/)
- Use type hints for all function signatures
- Maximum line length: 100 characters
- Use f-strings for string formatting
- Docstrings in Google style

```python
def generate_tool_description(name: str, category: str) -> str:
    """Generate an SEO-optimized tool description.

    Args:
        name: The tool name
        category: The tool category

    Returns:
        A formatted description string
    """
    return f"Free {name} - Generate {category.lower()} with AI"
```

### Shell Scripts

- Use `#!/bin/bash` shebang
- Set `set -euo pipefail` for safety
- Use functions for reusable logic
- Comment non-obvious commands

## Testing

### Running Tests

```bash
# Run all tests
./scripts/test.sh

# Run specific test file
python -m pytest tests/test_openrouter_manager.py -v

# Run with coverage
python -m pytest --cov=src tests/

# Run integration tests
python -m pytest tests/integration/ -v
```

### Test Categories

- **Unit Tests** — Test individual functions and classes
- **Integration Tests** — Test service interactions
- **E2E Tests** — Test complete workflows

## Security

### Reporting Security Issues

See [SECURITY.md](SECURITY.md) for our responsible disclosure process.

### Security Best Practices

- Never commit secrets or API keys
- Run `./scripts/security_scan.sh` before submitting PRs
- Use environment variables for all configuration
- Follow the principle of least privilege

## Getting Help

- Open a [Discussion](https://github.com/<your-username>/zeustark/discussions)
- Join our [Discord](https://discord.gg/zeustark)
- Check the [Documentation](https://zeustark.dev/docs)

---

Thank you for contributing to ZeusTark! 🚀
