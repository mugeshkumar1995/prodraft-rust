# Bundle the locked release engine for Debug, Profile and Release builds.
find_program(PRODRAFT_CARGO cargo)
if(NOT PRODRAFT_CARGO)
  message(FATAL_ERROR "Install Rust with rustup (MSVC toolchain), then restart the build.")
endif()
if(CMAKE_VS_PLATFORM_NAME STREQUAL "ARM64")
  set(RUST_TARGET aarch64-pc-windows-msvc)
else()
  set(RUST_TARGET x86_64-pc-windows-msvc)
endif()
set(RUST_OUTPUT "${CMAKE_BINARY_DIR}/rust")
set(RUST_DLL "${RUST_OUTPUT}/${RUST_TARGET}/release/prodraft_engine.dll")
add_custom_target(prodraft_engine
  COMMAND "${PRODRAFT_CARGO}" build --release --locked
          --target "${RUST_TARGET}" --target-dir "${RUST_OUTPUT}"
  WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}/../rust"
  BYPRODUCTS "${RUST_DLL}"
  VERBATIM
)
add_dependencies(${BINARY_NAME} prodraft_engine)
install(FILES "${RUST_DLL}" DESTINATION "${INSTALL_BUNDLE_LIB_DIR}" COMPONENT Runtime)
