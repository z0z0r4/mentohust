cmake_minimum_required(VERSION 3.16)
project(mentohust VERSION 0.4.0 LANGUAGES C)

include(GNUInstallDirs)
include(CheckIncludeFile)
include(CTest)

option(STATIC_BUILD "Build fully static binary" OFF)
option(ENABLE_NOTIFY "Enable desktop libnotify support via dlopen" OFF)
option(ENABLE_ENCODE_PASS "Encode password in mentohust.conf" ON)
option(ENABLE_ARP "Enable ARP binding and spoof detection" ON)
option(INSTALL_SYSTEMD "Install systemd service unit files" OFF)
set(PCAP_LINK_MODE "auto" CACHE STRING "How to use libpcap: auto | direct | dyload")

set(MENTOHUST_CORE_SOURCES
    src/myini.c
    src/md5.c
    src/mycheck.c
    src/dlfunc.c
    src/myfunc.c
    src/gbk2utf8.c
    src/mystate.c
    src/myconfig.c
    src/byte_order.c
    src/checkV4.c
    src/rjmd5.c
    src/rjripemd128.c
    src/rjsha1.c
    src/rjtiger.c
    src/rjtiger_sbox.c
    src/rjwhirlpool.c
    src/rjwhirlpool_sbox.c
)

add_executable(mentohust
    src/mentohust.c
    ${MENTOHUST_CORE_SOURCES}
)

target_include_directories(mentohust PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/src)

target_compile_definitions(mentohust PRIVATE
    _DEFAULT_SOURCE
    _BSD_SOURCE
    _DARWIN_C_SOURCE
    VERSION="${PROJECT_VERSION}"
    PACKAGE_BUGREPORT="https://github.com/z0z0r4/mentohust/issues"
)

if(APPLE)
    target_compile_definitions(mentohust PRIVATE MAC_OS)
endif()

if(NOT ENABLE_NOTIFY)
    target_compile_definitions(mentohust PRIVATE NO_NOTIFY)
endif()

if(NOT ENABLE_ENCODE_PASS)
    target_compile_definitions(mentohust PRIVATE NO_ENCODE_PASS)
endif()

if(NOT ENABLE_ARP)
    target_compile_definitions(mentohust PRIVATE NO_ARP)
endif()

target_compile_options(mentohust PRIVATE
    -Wall
    -Wextra
    -Wno-unused-parameter
    -Wno-sign-compare
    -fno-strict-aliasing
)

# Locate libpcap when PCAP_LINK_MODE is auto or direct, or STATIC_BUILD is ON
if(STATIC_BUILD)
    set(CMAKE_FIND_LIBRARY_SUFFIXES ".a")
    set(USE_DIRECT_PCAP ON)
elseif(PCAP_LINK_MODE STREQUAL "direct")
    set(USE_DIRECT_PCAP ON)
elseif(PCAP_LINK_MODE STREQUAL "dyload")
    set(USE_DIRECT_PCAP OFF)
else()
    find_path(PCAP_INCLUDE_DIR NAMES pcap.h pcap/pcap.h)
    find_library(PCAP_LIBRARY NAMES pcap)
    if(PCAP_LIBRARY)
        set(USE_DIRECT_PCAP ON)
    else()
        set(USE_DIRECT_PCAP OFF)
    endif()
endif()

if(USE_DIRECT_PCAP)
    find_path(PCAP_INCLUDE_DIR NAMES pcap.h pcap/pcap.h)
    find_library(PCAP_LIBRARY NAMES pcap REQUIRED)
    target_compile_definitions(mentohust PRIVATE NO_DYLOAD)
    if(PCAP_INCLUDE_DIR)
        target_include_directories(mentohust PRIVATE ${PCAP_INCLUDE_DIR})
        target_compile_definitions(mentohust PRIVATE HAVE_PCAP_H)
    endif()
    target_link_libraries(mentohust PRIVATE ${PCAP_LIBRARY})
    if(STATIC_BUILD AND NOT APPLE)
        target_link_options(mentohust PRIVATE -static)
    endif()
else()
    if(CMAKE_DL_LIBS)
        target_link_libraries(mentohust PRIVATE ${CMAKE_DL_LIBS})
    endif()
endif()

if(ENABLE_NOTIFY AND CMAKE_DL_LIBS)
    target_link_libraries(mentohust PRIVATE ${CMAKE_DL_LIBS})
endif()

# Install targets
install(TARGETS mentohust RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES src/mentohust.conf DESTINATION /etc PERMISSIONS OWNER_READ OWNER_WRITE)
install(FILES mentohust.1 DESTINATION ${CMAKE_INSTALL_MANDIR}/man1)

if(INSTALL_SYSTEMD)
    install(FILES
        packaging/systemd/mentohust.service
        packaging/systemd/mentohust@.service
        DESTINATION /usr/lib/systemd/system
    )
endif()

# Unit & smoke tests
if(BUILD_TESTING)
    add_executable(test_core
        tests/test_core.c
        src/gbk2utf8.c
        src/md5.c
        src/byte_order.c
        src/checkV4.c
        src/rjmd5.c
        src/rjripemd128.c
        src/rjsha1.c
        src/rjtiger.c
        src/rjtiger_sbox.c
        src/rjwhirlpool.c
        src/rjwhirlpool_sbox.c
    )
    target_include_directories(test_core PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/src)
    target_compile_definitions(test_core PRIVATE _DEFAULT_SOURCE)
    target_compile_options(test_core PRIVATE -fno-strict-aliasing)
    if(STATIC_BUILD AND NOT APPLE)
        target_link_options(test_core PRIVATE -static)
    endif()

    add_test(NAME core_unit_tests COMMAND test_core)
    add_test(NAME cli_version COMMAND mentohust --version)
    add_test(NAME cli_help COMMAND mentohust --help)
    find_program(PYTHON3_EXECUTABLE python3)
    if(PYTHON3_EXECUTABLE AND NOT CMAKE_CROSSCOMPILING)
        add_test(
            NAME interactive_pty_wizard
            COMMAND ${PYTHON3_EXECUTABLE} ${CMAKE_CURRENT_SOURCE_DIR}/tests/test_interactive_pty.py --with-nic-discovery $<TARGET_FILE:mentohust>
        )
    endif()
endif()
