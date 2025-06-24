"""
This module extension gathers miscellaneous files, binaries, and pdks
from a OpenROAD-flow-scripts docker image and provides rules for its
build stages.
"""

load("@bazel_tools//tools/build_defs/repo:http.bzl", "http_archive")
load("@bazel_tools//tools/build_defs/repo:utils.bzl", "maybe")
load("//:config.bzl", "global_config")
load("//:docker.bzl", "docker_pkg")

_default_tag = tag_class(
    attrs = {
        "image": attr.string(
            mandatory = True,
        ),
        "sha256": attr.string(
            mandatory = False,
        ),
        "makefile": attr.label(
            mandatory = False,
            default = Label("@docker_orfs//:makefile"),
        ),
        "pdk": attr.label(
            mandatory = False,
            default = Label("@docker_orfs//:asap7"),
        ),
        "makefile_yosys": attr.label(
            mandatory = False,
            default = Label("@docker_orfs//:makefile_yosys"),
        ),
        "openroad": attr.label(
            mandatory = False,
            cfg = "exec",
            default = Label("@docker_orfs//:openroad"),
        ),
        "yosys": attr.label(
            mandatory = False,
            cfg = "exec",
            default = Label("@docker_orfs//:yosys"),
        ),
        "yosys_abc": attr.label(
            mandatory = False,
            cfg = "exec",
            default = Label("@docker_orfs//:yosys-abc"),
        ),
    },
)

_local_tag = tag_class(
    attrs = {},
)

def _orfs_dependencies():
    maybe(
        http_archive,
        name = "com_github_nixos_patchelf_download",
        build_file_content = """
    export_files(
      ["bin/patchelf"],
      visibility = ["//visibility:public"],
    )
    """,
        sha256 = "ce84f2447fb7a8679e58bc54a20dc2b01b37b5802e12c57eece772a6f14bf3f0",
        urls = ["https://github.com/NixOS/patchelf/releases/download/0.18.0/patchelf-0.18.0-x86_64.tar.gz"],
    )

def _local_orfs_impl(repository_ctx):
    # Create a BUILD file that points to local filesystem paths
    repository_ctx.file(
        "BUILD.bazel",
        """
load("@bazel-orfs//:openroad.bzl", "orfs_pdk")

exports_files(
    glob([
        "OpenROAD-flow-scripts/**/*.tcl",
        "OpenROAD-flow-scripts/flow/platforms/asap7/**/*.v",
    ]),
    visibility = ["//visibility:public"],
)

filegroup(
    name = "openroad",
    srcs = ["OpenROAD-flow-scripts/tools/install/OpenROAD/bin/openroad"],
    visibility = ["//visibility:public"],
)

filegroup(
    name = "sta",
    srcs = ["OpenROAD-flow-scripts/tools/install/OpenROAD/bin/sta"],
    visibility = ["//visibility:public"],
)

filegroup(
    name = "yosys",
    srcs = ["OpenROAD-flow-scripts/tools/install/yosys/bin/yosys"],
    visibility = ["//visibility:public"],
)

filegroup(
    name = "make",
    srcs = ["/usr/bin/make"],
    visibility = ["//visibility:public"],
)

filegroup(
    name = "yosys-abc",
    srcs = ["OpenROAD-flow-scripts/tools/install/yosys/bin/yosys-abc"],
    visibility = ["//visibility:public"],
)

filegroup(
    name = "klayout",
    srcs = ["/usr/bin/klayout"],
    visibility = ["//visibility:public"],
)

MAKEFILE_SHARED = [
    "OpenROAD-flow-scripts/flow/util/utils.mk",
    "OpenROAD-flow-scripts/flow/scripts/*.py",
    "OpenROAD-flow-scripts/flow/scripts/*.sh",
    "OpenROAD-flow-scripts/flow/scripts/*.yaml",
    "OpenROAD-flow-scripts/flow/scripts/*.mk",
]

filegroup(
    name = "makefile_yosys",
    srcs = ["OpenROAD-flow-scripts/flow/Makefile"],
    data = glob(MAKEFILE_SHARED + [
        "OpenROAD-flow-scripts/flow/scripts/*.script",
        "OpenROAD-flow-scripts/flow/scripts/util.tcl",
        "OpenROAD-flow-scripts/flow/scripts/synth*.tcl",
        "OpenROAD-flow-scripts/flow/util/preprocessLib.py",
        "OpenROAD-flow-scripts/flow/util/merge_lib.py",
    ]),
    visibility = ["//visibility:public"],
)

filegroup(
    name = "makefile",
    srcs = ["OpenROAD-flow-scripts/flow/Makefile"],
    data = glob(MAKEFILE_SHARED + [
        "OpenROAD-flow-scripts/flow/util/*.py",
        "OpenROAD-flow-scripts/flow/util/*.sh",
        "OpenROAD-flow-scripts/flow/scripts/*.tcl",
    ]),
    visibility = ["//visibility:public"],
)

[orfs_pdk(
    name = pdk,
    config = ":OpenROAD-flow-scripts/flow/platforms/{pdk}/config.mk".format(pdk = pdk),
    srcs = glob([
                    "OpenROAD-flow-scripts/flow/platforms/{pdk}/**/*.{ext}".format(pdk = pdk, ext = ext)
                    for ext in [
                        "gds",
                        "lef",
                        "lib",
                        "lyt",
                        "mk",
                        "rules",
                        "tcl",
                        "v",
                    ] + {
                        "sky130hd": ["tlef"],
                        "asap7": ["lib.gz", "sdc"],
                    }.get(pdk, [])
                ] +
                ["OpenROAD-flow-scripts/flow/platforms/common/**/*.v"]),
    visibility = ["//visibility:public"],
) for pdk in [
    "asap7",
    "sky130hd",
    "ihp-sg13g2",
]]
""",
    )
    
    # Create symlinks to the actual filesystem locations
    repository_ctx.symlink("/OpenROAD-flow-scripts", "OpenROAD-flow-scripts")

local_orfs = repository_rule(
    implementation = _local_orfs_impl,
    doc = "Repository that provides access to locally installed OpenROAD tools",
)

def _orfs_repositories_impl(module_ctx):
    _orfs_dependencies()

    # Handle default (Docker) mode
    for default in module_ctx.modules[0].tags.default:
        docker_pkg(
            name = "docker_orfs",
            image = default.image,
            sha256 = default.sha256,
            build_file = ":docker.BUILD.bazel",
            timeout = 3600,
            patch_cmds = [
                "find . -name BUILD.bazel -delete",
            ],
        )
        global_config(
            name = "config",
            makefile = default.makefile,
            pdk = default.pdk,
            makefile_yosys = default.makefile_yosys,
            openroad = default.openroad,
            yosys = default.yosys,
            yosys_abc = default.yosys_abc,
        )
    
    # Handle local mode
    for local in module_ctx.modules[0].tags.local:
        local_orfs(
            name = "docker_orfs",  # Same name so other code doesn't need to change
        )
        global_config(
            name = "config",
            makefile = Label("@docker_orfs//:makefile"),
            pdk = Label("@docker_orfs//:asap7"),
            makefile_yosys = Label("@docker_orfs//:makefile_yosys"),
            openroad = Label("@docker_orfs//:openroad"),
            yosys = Label("@docker_orfs//:yosys"),
            yosys_abc = Label("@docker_orfs//:yosys-abc"),
        )

orfs_repositories = module_extension(
    implementation = _orfs_repositories_impl,
    tag_classes = {
        "default": _default_tag,
        "local": _local_tag,
    },
)
