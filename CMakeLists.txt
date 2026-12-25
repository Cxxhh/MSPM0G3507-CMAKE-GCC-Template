cmake_minimum_required(VERSION 3.20)

if(NOT CMAKE_TOOLCHAIN_FILE)
    set(CMAKE_TOOLCHAIN_FILE "${CMAKE_CURRENT_LIST_DIR}/cmake/arm-none-eabi.cmake" CACHE FILEPATH "Cross compilation toolchain")
endif()

project(mspm0g3507 LANGUAGES C ASM)

set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)

set(SEEKFREE_DIR "${CMAKE_CURRENT_SOURCE_DIR}/third_party/seekfree")
set(SDK_DIR "${SEEKFREE_DIR}/sdk")

file(GLOB SEEKFREE_SOURCES CONFIGURE_DEPENDS
    "${SEEKFREE_DIR}/zf_common/*.c"
    "${SEEKFREE_DIR}/zf_components/*.c"
    "${SEEKFREE_DIR}/zf_device/*.c"
    "${SEEKFREE_DIR}/zf_driver/*.c")
file(GLOB DRIVERLIB_SOURCES CONFIGURE_DEPENDS
    "${SDK_DIR}/ti/driverlib/*.c"
    "${SDK_DIR}/ti/driverlib/m0p/*.c"
    "${SDK_DIR}/ti/driverlib/m0p/sysctl/*.c")

# The supplied SysConfig source overrides four DriverLib clock functions;
# their DriverLib definitions are weak so the other SDK APIs remain available.

add_executable(${PROJECT_NAME}
    src/main.c
    src/isr.c
    src/startup_mspm0g350x_gcc.c
    "${SDK_DIR}/ti_config/ti_msp_dl_config.c"
    ${SEEKFREE_SOURCES}
    ${DRIVERLIB_SOURCES})

set_target_properties(${PROJECT_NAME} PROPERTIES SUFFIX ".elf")
target_include_directories(${PROJECT_NAME} PRIVATE
    include
    "${SDK_DIR}"
    "${SDK_DIR}/third_party/CMSIS/Core/Include"
    "${SDK_DIR}/ti_config"
    "${SEEKFREE_DIR}/zf_common"
    "${SEEKFREE_DIR}/zf_components"
    "${SEEKFREE_DIR}/zf_device"
    "${SEEKFREE_DIR}/zf_driver")
target_compile_definitions(${PROJECT_NAME} PRIVATE __MSPM0G3507__)
target_compile_options(${PROJECT_NAME} PRIVATE
    -mcpu=cortex-m0plus -mthumb -mfloat-abi=soft
    -ffunction-sections -fdata-sections
    $<$<CONFIG:Debug>:-Og;-g3>
    $<$<CONFIG:Release>:-O2>)
target_link_options(${PROJECT_NAME} PRIVATE
    -mcpu=cortex-m0plus -mthumb -mfloat-abi=soft
    --specs=nano.specs --specs=nosys.specs -nostartfiles
    "-T${CMAKE_CURRENT_SOURCE_DIR}/mspm0g3507.lds"
    "-Wl,-Map=${CMAKE_CURRENT_BINARY_DIR}/${PROJECT_NAME}.map"
    -Wl,--gc-sections -Wl,--print-memory-usage)
set_property(TARGET ${PROJECT_NAME} APPEND PROPERTY LINK_DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/mspm0g3507.lds")
target_link_libraries(${PROJECT_NAME} PRIVATE "${SEEKFREE_DIR}/zf_device/zf_device_config.lib" m)

add_custom_command(TARGET ${PROJECT_NAME} POST_BUILD
    COMMAND ${CMAKE_SIZE} $<TARGET_FILE:${PROJECT_NAME}>
    COMMAND ${CMAKE_OBJCOPY} -O ihex $<TARGET_FILE:${PROJECT_NAME}> "${CMAKE_CURRENT_BINARY_DIR}/${PROJECT_NAME}.hex"
    COMMAND ${CMAKE_OBJCOPY} -O binary $<TARGET_FILE:${PROJECT_NAME}> "${CMAKE_CURRENT_BINARY_DIR}/${PROJECT_NAME}.bin"
    VERBATIM)
