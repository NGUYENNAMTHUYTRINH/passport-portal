import subprocess
import sys

print("=" * 60)
print("PASSPORT APP - TEST SUITE EXECUTION")
print("=" * 60)
print()

# Run pytest
result = subprocess.run(
    [sys.executable, "-m", "pytest", "test/", "-v", "--tb=short"],
    capture_output=True,
    text=True
)

print(result.stdout)
if result.stderr:
    print("STDERR:", result.stderr)

print()
print("=" * 60)
print(f"Test run completed with exit code: {result.returncode}")
print("=" * 60)

sys.exit(result.returncode)
