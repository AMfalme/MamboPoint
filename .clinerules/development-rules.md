## CRITICAL: Source Code Editing Restrictions

These instructions take priority over other implementation preferences.

### PROHIBITED SOURCE FILE EDITING METHODS

Never use the following methods to create, modify, rewrite or patch Dart source files:

- Shell heredocs (`cat <<EOF`, `cat <<'EOF'`, etc.).
- Python scripts that generate or modify Dart source files.
- Python string replacement scripts.
- Shell commands that write source code using redirection (`>`, `>>`).
- Complex `sed`, `awk` or Perl replacements.
- Temporary scripts created to bypass native file editing.

### REQUIRED EDITING METHOD

Use Cline's native file editing tools:

1. Read the existing file.
2. Understand its structure and dependencies.
3. Use the native file editing or patching tool to modify the required code.
4. Inspect the resulting file.
5. Run Dart formatting and analysis.

### WHEN NATIVE EDITING FAILS

Do not automatically fall back to Python, heredocs or shell-based source generation.

Instead:
1. Stop the failed editing attempt.
2. Re-read the target file.
3. Reduce the modification to a smaller logical change.
4. Retry using native file editing.
5. If native editing continues to fail, explain the limitation and request guidance.

### IMPORTANT DISTINCTION

Terminal commands are permitted for executing development tools, including:

- `dart format`
- `flutter analyze`
- `flutter test`
- `flutter build web`
- Git operations
- Firebase deployment commands when authorized.

The restriction applies to generating or modifying source files through shell scripts.

Do not claim that a source file has been updated until its contents have been inspected and verified.