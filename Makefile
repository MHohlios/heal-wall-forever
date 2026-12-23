.PHONY: check lint test bench package-check

check: lint test

lint:
	luacheck .

test:
	busted

# Prints the benchmark's numbers: what each kind of work costs in a 40-player raid
bench:
	HEALWALL_BENCH=1 busted spec/benchmark_spec.lua

# Lists the tracked files CurseForge would package: .pkgmeta's ignore list
# applied to git ls-files, with dotfiles dropped as the packager does.
package-check:
	@git ls-files | grep -v '^\.' | grep -v '/\.' | while read -r f; do \
		sed -n 's/^  - //p' .pkgmeta | grep -qxF "$${f%%/*}" || echo "$$f"; \
	done
