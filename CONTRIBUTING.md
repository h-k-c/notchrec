# Contributing to VideoLoom

Thank you for your interest in contributing to VideoLoom! This guide will help you get started.

## 贡献指南 / Contribution Guide

###  Ways to Contribute

- 🐛 **Report bugs** — File an issue with clear reproduction steps
- 💡 **Suggest features** — Open a feature request with your use case
- 📝 **Improve docs** — Fix typos, add examples, or improve translations
-  **Submit code** — Fork, branch, and open a pull request

### 🛠️ Development Setup

```bash
# 1. Clone the repository
git clone https://github.com/h-k-c/videoloom.git
cd videoloom

# 2. Build the project
cd RecorderEngine
swift build

# 3. Run tests
swift test

# 4. Package for local testing
cd ..
./scripts/package_app.sh
```

### 📋 Pull Request Process

1. **Fork** the repository and create your branch from `main`
2. **Write tests** if you're adding or fixing functionality
3. **Ensure all tests pass**: `swift test`
4. **Update documentation** if your change affects user-facing behavior
5. **Open a PR** with a clear description of what changed and why

### 🎯 Code Style

- Follow Swift API Design Guidelines
- Use SwiftLint rules where applicable
- Keep functions focused and well-documented
- Prefer value types over reference types where possible

### 📄 License

By contributing, you agree that your contributions will be licensed under the MIT License.
