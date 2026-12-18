cmake_minimum_required(VERSION 3.21)
project(okem_ui VERSION 0.1.0 LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
find_package(Qt6 6.5 REQUIRED COMPONENTS Quick QuickControls2)
qt_standard_project_setup(REQUIRES 6.5)
if(Qt6_VERSION VERSION_GREATER_EQUAL 6.8)
    qt_policy(SET QTP0004 NEW)
endif()
qt_add_executable(okem-ui main.cpp shellprocess.h shellprocess.cpp)
# App icons are generated from qml/assets/icons/icons.json by
# scripts/generate-icons.py; editing the spec regenerates them on build.
find_package(Python3 REQUIRED COMPONENTS Interpreter)
set(ICON_SPEC ${CMAKE_CURRENT_SOURCE_DIR}/qml/assets/icons/icons.json)
set(ICON_GENERATOR ${CMAKE_CURRENT_SOURCE_DIR}/../scripts/generate-icons.py)
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS ${ICON_SPEC})
file(READ ${ICON_SPEC} ICON_JSON)
string(JSON ICON_COUNT LENGTH ${ICON_JSON} icons)
set(APP_ICONS)
list(APPEND APP_ICONS qml/assets/icons/icon-shape.js)
math(EXPR ICON_LAST "${ICON_COUNT} - 1")
foreach(i RANGE ${ICON_LAST})
    string(JSON icon_name MEMBER ${ICON_JSON} icons ${i})
    list(APPEND APP_ICONS qml/assets/icons/${icon_name}.svg)
endforeach()
list(TRANSFORM APP_ICONS PREPEND ${CMAKE_CURRENT_SOURCE_DIR}/ OUTPUT_VARIABLE APP_ICON_PATHS)
add_custom_command(OUTPUT ${APP_ICON_PATHS}
    COMMAND ${Python3_EXECUTABLE} ${ICON_GENERATOR}
    DEPENDS ${ICON_SPEC} ${ICON_GENERATOR}
    COMMENT "Generating app icons from icons.json")
set_source_files_properties(qml/Sharpie.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)
qt_add_qml_module(okem-ui
    URI OkemShell VERSION 1.0
    QML_FILES qml/Sharpie.qml qml/MotionMath.js qml/MotionValue.qml qml/MotionFollow.qml qml/MotionPulse.qml qml/MotionColor.qml
    QML_FILES qml/Main.qml qml/Shell.qml qml/IconSurface.qml qml/SignalIcon.qml qml/ClockView.qml qml/CalendarView.qml qml/WeatherView.qml qml/HomeWidget.qml qml/WeatherGlyph.qml qml/AppStyle.js
    RESOURCES qml/assets/landscape.svg qml/assets/wallpapers/think-different.jpg qml/assets/wallpapers/dreamy-manga-girl.jpg qml/assets/wallpapers/README.md qml/assets/mountain-mist.svg
        qml/TerminalView.qml qml/BasicTerminal.qml qml/assets/icons/README.md qml/assets/icons/icons.json ${APP_ICONS}
        qml/assets/mountain-clock-ridge.svg qml/assets/fonts/BarlowCondensed-ExtraLight.ttf
        qml/assets/fonts/OFL.txt qml/assets/fonts/Satoshi-Variable.ttf qml/assets/fonts/Satoshi-FFL.txt)
target_link_libraries(okem-ui PRIVATE Qt6::Quick Qt6::QuickControls2)
install(TARGETS okem-ui RUNTIME DESTINATION bin)
include(CTest)
if(BUILD_TESTING)
    find_program(QMLTESTRUNNER NAMES qmltestrunner HINTS /usr/lib/qt6/bin)
    if(QMLTESTRUNNER)
        add_test(NAME shell-interactions COMMAND ${QMLTESTRUNNER} -input ${CMAKE_CURRENT_SOURCE_DIR}/tests)
        set_tests_properties(shell-interactions PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QUICK_BACKEND=software")
    endif()
endif()
