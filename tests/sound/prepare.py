#!/usr/bin/env python3
"""After apply.py: adds the sound test, and lets this checkout's app trust a throwaway test key.
Never run for a build that people get."""
import json
import pathlib
import shutil
import sys

here = pathlib.Path(__file__).resolve().parent
app = pathlib.Path(sys.argv[1]).resolve() / "examples/hello_a2a"
key = json.loads(pathlib.Path(sys.argv[2]).read_text())
shutil.copy(here / "sound_test.mm", app)
gate = app / "AgentOneGate.mm"
gate.write_text(f'#define AGENT_ONE_KID "test"\n#define AGENT_ONE_KEY_X "{key["x"]}"\n'
                f'#define AGENT_ONE_KEY_Y "{key["y"]}"\n' + gate.read_text())
with (app / "CMakeLists.txt").open("a") as cmake:
    cmake.write("""
add_executable(bandmate_sound_test
    sound_test.mm HelloA2aProcessor.mm HelloA2aExport.mm HelloA2aLiveStyle.cc
    calibration/sweep_generator.cc calibration/matched_filter.cc calibration/calibration_engine.cc
    ${CMAKE_CURRENT_SOURCE_DIR}/../common/cpp/magenta_paths.cpp)
target_include_directories(bandmate_sound_test PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}
    ${CMAKE_CURRENT_SOURCE_DIR}/calibration ${CMAKE_CURRENT_SOURCE_DIR}/../common/cpp)
set_source_files_properties(sound_test.mm PROPERTIES COMPILE_OPTIONS "-fobjc-arc")
target_link_libraries(bandmate_sound_test PRIVATE magentart::core "-framework Accelerate" "-framework Foundation"
    "-framework AVFoundation" "-framework AudioToolbox" "-framework CoreAudio")
""")
