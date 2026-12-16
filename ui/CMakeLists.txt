cmake_minimum_required(VERSION 3.21)
project(okem_ui VERSION 0.1.0 LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
find_package(Qt6 6.5 REQUIRED COMPONENTS Quick QuickControls2)
qt_standard_project_setup(REQUIRES 6.5)
if(Qt6_VERSION VERSION_GREATER_EQUAL 6.8)
    qt_policy(SET QTP0004 NEW)
endif()
qt_add_executable(okem-ui main.cpp)
qt_add_qml_module(okem-ui
    URI OkemShell VERSION 1.0
    QML_FILES qml/Main.qml qml/Shell.qml qml/SignalIcon.qml
    RESOURCES qml/assets/landscape.svg qml/assets/wallpapers/dreamy-manga-girl.jpg qml/assets/wallpapers/README.md qml/assets/mountain-mist.svg
        qml/TerminalView.qml qml/assets/icons/README.md
        qml/assets/mountain-clock-ridge.svg qml/assets/fonts/BarlowCondensed-ExtraLight.ttf
        qml/assets/fonts/OFL.txt)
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
