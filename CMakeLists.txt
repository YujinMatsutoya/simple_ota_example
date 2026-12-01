# The following lines of boilerplate have to be in your project's CMakeLists
# in this exact order for cmake to work correctly
cmake_minimum_required(VERSION 3.22)


include($ENV{IDF_PATH}/tools/cmake/project.cmake)
# "Trim" the build. Include the minimal set of components, main, and anything it depends on.
idf_build_set_property(MINIMAL_BUILD ON)
# Firmware version. Embedded in the app description and compared against the server's version.json.
# Override per build with: idf.py -B build_v2 -DPROJECT_VER=2.0.0 build
if(NOT DEFINED PROJECT_VER)
    set(PROJECT_VER "1.0.0")
endif()
project(simple_ota)
