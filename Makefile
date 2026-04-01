PROJECT_ROOT := $(abspath $(dir $(lastword $(MAKEFILE_LIST))))
GODOT_BIN ?= godot4
LOG_DIR := $(PROJECT_ROOT)/.logs

.PHONY: help version check headless-check headless-verbose headless-log python-sdk-check python-sdk-demo python-sdk-benchmark-demo doctrine-train-smoke doctrine-train-v2-smoke arena-track-dry-run arena-track-smoke arena-track-mirror-dry-run arena-track-mirror-smoke arena-match-export-smoke real-map-import-check real-map-import-sample nato-symbols test test-report clean-logs

help:
	@printf "Iron Doctrine dev commands\n\n"
	@printf "  make version            Show the Godot binary version\n"
	@printf "  make check              Run python, headless, and GDScript checks\n"
	@printf "  make headless-check     Run the project in headless smoke-test mode\n"
	@printf "  make headless-verbose   Run the headless smoke test with verbose stdout\n"
	@printf "  make headless-log       Print the latest headless log\n"
	@printf "  make python-sdk-check   Verify the Python SDK scaffold compiles\n"
	@printf "  make python-sdk-demo    Run the example Python bot against the headless bridge\n"
	@printf "  make python-sdk-benchmark-demo  Run the curriculum benchmark baseline demo\n"
	@printf "  make doctrine-train-smoke  Run a small doctrine random-search training pass\n"
	@printf "  make doctrine-train-v2-smoke  Run the constrained v2 doctrine training smoke pass\n"
	@printf "  make arena-track-dry-run  Validate the Arena Track v0 config scaffold\n"
	@printf "  make arena-track-smoke  Run a tiny live Arena Track v0 smoke pass\n"
	@printf "  make arena-track-mirror-dry-run  Validate the fully mirrored Arena Track config scaffold\n"
	@printf "  make arena-track-mirror-smoke  Run a tiny live fully mirrored Arena Track smoke pass\n"
	@printf "  make arena-match-export-smoke  Export storyboard/GIF for a smoke arena match\n"
	@printf "  make real-map-import-check  Verify the frozen real-map import pipeline is deterministic\n"
	@printf "  make real-map-import-sample Rebuild the sample real-map compiled artifacts in-repo\n"
	@printf "  make nato-symbols       Regenerate NATO APP-6 unit symbol SVG assets\n"
	@printf "  make test               Run the GDScript test runner in headless mode\n"
	@printf "  make test-report        Print the latest per-suite test report\n"
	@printf "  make clean-logs         Remove generated runtime logs\n"
	@printf "\nOverrides:\n"
	@printf "  GODOT_BIN=/path/to/godot4 make headless-check\n"

version:
	@GODOT_BIN="$(GODOT_BIN)" "$(PROJECT_ROOT)/tools/debug/godot_version.sh"

check: python-sdk-check real-map-import-check headless-check test
	@printf "All Iron Doctrine checks passed.\n"

headless-check:
	@GODOT_BIN="$(GODOT_BIN)" "$(PROJECT_ROOT)/tools/debug/headless_check.sh"

headless-verbose:
	@GODOT_BIN="$(GODOT_BIN)" VERBOSE=1 "$(PROJECT_ROOT)/tools/debug/headless_check.sh"

headless-log:
	@mkdir -p "$(LOG_DIR)"
	@if [ -f "$(LOG_DIR)/headless_check.latest.log" ]; then \
		cat "$(LOG_DIR)/headless_check.latest.log"; \
	else \
		printf "No headless log found at %s\n" "$(LOG_DIR)/headless_check.latest.log"; \
	fi

python-sdk-check:
	@python3 -m py_compile \
		"$(PROJECT_ROOT)/tools/python_sdk/__init__.py" \
		"$(PROJECT_ROOT)/tools/python_sdk/client.py" \
		"$(PROJECT_ROOT)/tools/python_sdk/smoke_test.py" \
		"$(PROJECT_ROOT)/tools/python_sdk/training/__init__.py" \
		"$(PROJECT_ROOT)/tools/python_sdk/training/train_doctrine_random_search.py" \
		"$(PROJECT_ROOT)/tools/python_sdk/training/run_doctrine_arena.py"
	@cd "$(PROJECT_ROOT)/tools/python_sdk" && python3 smoke_test.py
	@printf "Python SDK scaffold compiled successfully.\n"

python-sdk-demo:
	@cd "$(PROJECT_ROOT)/tools/python_sdk/examples" && python3 probe_and_push.py

python-sdk-benchmark-demo:
	@cd "$(PROJECT_ROOT)/tools/python_sdk/examples" && python3 run_curriculum_suite.py

doctrine-train-smoke:
	@cd "$(PROJECT_ROOT)/tools/python_sdk" && python3 training/train_doctrine_random_search.py \
		--config "$(PROJECT_ROOT)/tools/python_sdk/training/configs/fair_crossroads_doctrine_search_01.json" \
		--run-id doctrine_train_smoke \
		--candidate-count 8 \
		--top-k 3 \
		--eval-seeds 20260329,20260330

doctrine-train-v2-smoke:
	@cd "$(PROJECT_ROOT)/tools/python_sdk" && python3 training/train_doctrine_random_search.py \
		--config "$(PROJECT_ROOT)/tools/python_sdk/training/configs/fair_crossroads_doctrine_search_02.json" \
		--run-id doctrine_train_v2_smoke \
		--candidate-count 8 \
		--top-k 3 \
		--eval-seeds 20260329,20260330

arena-track-dry-run:
	@cd "$(PROJECT_ROOT)/tools/python_sdk" && python3 training/run_doctrine_arena.py \
		--config "$(PROJECT_ROOT)/tools/python_sdk/training/configs/fair_crossroads_arena_01.json" \
		--dry-run

arena-track-smoke:
	@cd "$(PROJECT_ROOT)/tools/python_sdk" && python3 training/run_doctrine_arena.py \
		--config "$(PROJECT_ROOT)/tools/python_sdk/training/configs/fair_crossroads_arena_01.json" \
		--run-id arena_track_smoke \
		--pool-size-blue 2 \
		--pool-size-red 2 \
		--matches-per-candidate 1 \
		--hall-of-fame-size 1 \
		--eval-seeds 20260329

arena-track-mirror-dry-run:
	@cd "$(PROJECT_ROOT)/tools/python_sdk" && python3 training/run_doctrine_arena.py \
		--config "$(PROJECT_ROOT)/tools/python_sdk/training/configs/fair_crossroads_arena_mirror_01.json" \
		--dry-run

arena-track-mirror-smoke:
	@cd "$(PROJECT_ROOT)/tools/python_sdk" && python3 training/run_doctrine_arena.py \
		--config "$(PROJECT_ROOT)/tools/python_sdk/training/configs/fair_crossroads_arena_mirror_01.json" \
		--run-id arena_track_mirror_smoke \
		--pool-size-blue 2 \
		--pool-size-red 2 \
		--matches-per-candidate 1 \
		--hall-of-fame-size 1 \
		--eval-seeds 20260329

arena-match-export-smoke: arena-track-smoke
	@python3 "$(PROJECT_ROOT)/tools/debug/export_arena_match_media.py" \
		--run-dir "$(PROJECT_ROOT)/.logs/training/arena_track_smoke" \
		--match-id match_001 \
		--godot-bin "$(GODOT_BIN)"

real-map-import-check:
	@python3 "$(PROJECT_ROOT)/tools/import/verify_real_map_import.py"

real-map-import-sample:
	@python3 "$(PROJECT_ROOT)/tools/import/import_real_map.py" --manifest "$(PROJECT_ROOT)/data/import_manifests/real_map_crossroads_01.json"

nato-symbols:
	@python3 "$(PROJECT_ROOT)/tools/debug/generate_nato_symbols.py"

test:
	@GODOT_BIN="$(GODOT_BIN)" "$(PROJECT_ROOT)/tools/debug/run_tests.sh"

test-report:
	@python3 "$(PROJECT_ROOT)/tools/debug/print_test_report.py"

clean-logs:
	@rm -rf "$(LOG_DIR)"
	@printf "Removed generated logs.\n"
