
cmake_minimum_required(VERSION 3.16)

project(HeatWaveAI VERSION 0.1 LANGUAGES CXX)

# ==========================================
# C++ CONFIGURATION
# ==========================================

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

# ==========================================
# QT DEPENDENCIES
# ==========================================

find_package(Qt6 6.8 REQUIRED COMPONENTS Quick Network)

qt_standard_project_setup(REQUIRES 6.8)

# ==========================================
# ANDROID OPENSSL SUPPORT
# ==========================================

if(ANDROID)
    include(FetchContent)

    FetchContent_Declare(
        android_openssl
        DOWNLOAD_EXTRACT_TIMESTAMP TRUE
        URL https://github.com/KDAB/android_openssl/archive/refs/heads/master.zip
    )

    FetchContent_MakeAvailable(android_openssl)

    include(
        ${android_openssl_SOURCE_DIR}/android_openssl.cmake
    )
endif()

# ==========================================
# SOURCE FILES
# ==========================================

set(APP_SOURCES
    "${CMAKE_CURRENT_SOURCE_DIR}/main.cpp"
    "${CMAKE_CURRENT_SOURCE_DIR}/CsvExporter.cpp"
    "${CMAKE_CURRENT_SOURCE_DIR}/CsvExporter.h"
    "${CMAKE_CURRENT_SOURCE_DIR}/ApiClient.cpp"
    "${CMAKE_CURRENT_SOURCE_DIR}/ApiClient.h"
    "${CMAKE_CURRENT_SOURCE_DIR}/HistoryStore.cpp"
    "${CMAKE_CURRENT_SOURCE_DIR}/HistoryStore.h"
    "${CMAKE_CURRENT_SOURCE_DIR}/AuthStore.cpp"
    "${CMAKE_CURRENT_SOURCE_DIR}/AuthStore.h"
)

# Verify source files exist.
foreach(SOURCE_FILE IN LISTS APP_SOURCES)
    if(NOT EXISTS "${SOURCE_FILE}")
        message(FATAL_ERROR
            "Required source file not found: ${SOURCE_FILE}"
        )
    endif()
endforeach()

# ==========================================
# APPLICATION EXECUTABLE
# ==========================================

qt_add_executable(appHeatWaveAI
    ${APP_SOURCES}
)

# ==========================================
# QML MODULE
# ==========================================

qt_add_qml_module(appHeatWaveAI
    URI HeatWaveAI
    VERSION 1.0

    QML_FILES
        Main.qml

        qml/AppShell.qml
        qml/AuthGate.qml

        qml/screens/SplashScreen.qml
        qml/screens/AuthScreen.qml
        qml/screens/HomeScreen.qml
        qml/screens/PredictScreen.qml
        qml/screens/ProfileScreen.qml
        qml/screens/HistoryScreen.qml

    RESOURCES
        assets/images/heatwave-ai-logo.png
        assets/images/splash-background.png
        assets/images/hud-ring.png

        assets/icons/google.svg
        assets/icons/github.svg
        assets/icons/microsoft.svg
)

# ==========================================
# ANDROID PACKAGE + STATUS BAR THEME
# ==========================================

if(ANDROID)

    if(NOT EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/android/AndroidManifest.xml")
        message(FATAL_ERROR
            "Android/AndroidManifest.xml not found!"
        )
    endif()

    if(NOT EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/android/res/values/styles.xml")
        message(FATAL_ERROR
            "Android status bar theme styles.xml not found!"
        )
    endif()

    set_target_properties(appHeatWaveAI PROPERTIES
        QT_ANDROID_PACKAGE_SOURCE_DIR
            "${CMAKE_CURRENT_SOURCE_DIR}/android"

        QT_ANDROID_TARGET_SDK_VERSION
            35
    )

    message(STATUS "HeatWaveAI Android custom theme enabled")
    message(STATUS "Android Target SDK: 35")

endif()

# ==========================================
# PACKAGE OPENSSL LIBRARIES FOR ANDROID
# ==========================================

if(ANDROID)
    add_android_openssl_libraries(appHeatWaveAI)
endif()

# ==========================================
# PLATFORM CONFIGURATION
# ==========================================

set_target_properties(appHeatWaveAI PROPERTIES
    MACOSX_BUNDLE_BUNDLE_VERSION ${PROJECT_VERSION}
    MACOSX_BUNDLE_SHORT_VERSION_STRING
        ${PROJECT_VERSION_MAJOR}.${PROJECT_VERSION_MINOR}
    MACOSX_BUNDLE TRUE
    WIN32_EXECUTABLE TRUE
)

# ==========================================
# LIBRARY LINKING
# ==========================================

target_link_libraries(appHeatWaveAI
    PRIVATE
        Qt6::Quick
        Qt6::Network
)

# ==========================================
# INSTALLATION
# ==========================================

include(GNUInstallDirs)

install(TARGETS appHeatWaveAI
    BUNDLE DESTINATION .
    LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}
    RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR}
)
