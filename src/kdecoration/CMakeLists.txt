cmake_minimum_required(VERSION 3.20)
project(monoplasma-kdecoration VERSION 1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

include(GNUInstallDirs)

find_package(Qt6 REQUIRED COMPONENTS Core Gui Widgets DBus)
find_package(KDecoration3 REQUIRED)
find_package(KF6CoreAddons REQUIRED)
find_package(KF6Config REQUIRED)
find_package(KF6KCMUtils REQUIRED)

# 1. Window decoration plugin
add_library(org.kde.monoplasma MODULE
    decoration.cpp
    decoration.h
    button.cpp
    button.h
    config.h
)

set_target_properties(org.kde.monoplasma PROPERTIES
    PREFIX ""
    LIBRARY_OUTPUT_NAME "org.kde.monoplasma"
)

target_link_libraries(org.kde.monoplasma PRIVATE
    Qt6::Core
    Qt6::Gui
    KDecoration3::KDecoration
    KF6::CoreAddons
    KF6::ConfigCore
)

# 2. KCM configuration dialog (Edit / pencil button in System Settings)
add_library(kcm_monoplasmadecoration MODULE
    kcm.cpp
    kcm.h
    config.h
)

set_target_properties(kcm_monoplasmadecoration PROPERTIES
    PREFIX ""
    LIBRARY_OUTPUT_NAME "kcm_monoplasmadecoration"
)

target_link_libraries(kcm_monoplasmadecoration PRIVATE
    Qt6::Core
    Qt6::Gui
    Qt6::Widgets
    Qt6::DBus
    KF6::CoreAddons
    KF6::ConfigCore
    KF6::KCMUtils
)

set(QT_PLUGIN_DIR "" CACHE PATH "Qt6 plugin installation directory")
if(NOT QT_PLUGIN_DIR)
    set(QT_PLUGIN_DIR "${CMAKE_INSTALL_LIBDIR}/qt6/plugins")
endif()

install(TARGETS org.kde.monoplasma
    DESTINATION "${QT_PLUGIN_DIR}/org.kde.kdecoration3"
)

install(TARGETS kcm_monoplasmadecoration
    DESTINATION "${QT_PLUGIN_DIR}/org.kde.kdecoration3.kcm"
)
