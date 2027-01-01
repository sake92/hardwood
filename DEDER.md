# Building Hardwood with Deder

An experiment: [Hardwood](https://github.com/hardwood-hq/hardwood) built with [Deder](https://sake92.github.io/deder), next to its Maven build. Not affiliated with the Hardwood project.

## Setup

- JDK 25 as `JAVA_HOME`
- The [Deder client](https://sake92.github.io/deder). `PklProject` sets Deder's version, 0.29.0. The plugins are snapshots, because their last release (0.9.0) lacks some of what the build needs.
- `.deder/server.properties` with the options ErrorProne and the Vector API need, `JAVA_OPTS` on one line:

```properties
JAVA_OPTS=--add-modules=jdk.incubator.vector --add-exports=jdk.compiler/com.sun.tools.javac.api=ALL-UNNAMED --add-exports=jdk.compiler/com.sun.tools.javac.file=ALL-UNNAMED --add-exports=jdk.compiler/com.sun.tools.javac.main=ALL-UNNAMED --add-exports=jdk.compiler/com.sun.tools.javac.model=ALL-UNNAMED --add-exports=jdk.compiler/com.sun.tools.javac.parser=ALL-UNNAMED --add-exports=jdk.compiler/com.sun.tools.javac.processing=ALL-UNNAMED --add-exports=jdk.compiler/com.sun.tools.javac.tree=ALL-UNNAMED --add-exports=jdk.compiler/com.sun.tools.javac.util=ALL-UNNAMED --add-opens=jdk.compiler/com.sun.tools.javac.code=ALL-UNNAMED --add-opens=jdk.compiler/com.sun.tools.javac.comp=ALL-UNNAMED
```

## Commands

```shell
./deder/prepare.sh                                          # schemas of the plugins, protoc; run once
deder exec                                                  # compile everything
deder exec -t test %Test ~%.WriteCoverageVerdictTest        # unit tests
deder exec -t test %IT -- --exclude-tags=native             # integration tests, need Docker
deder exec -t publishLocal                                  # into .deder-generated/m2
deder exec -t japicmpReport -m hardwood-api-report          # API changes since 1.1.0.Final, like tools/api-report.sh
deder exec -t javaFormatCheck                               # unused imports; `javaFormat` removes them
deder exec -t jmhList -m hardwood-micro-benchmarks          # JMH benchmarks
deder exec -t jmhRun -m hardwood-micro-benchmarks -- SimdBenchmark

# native CLI: set GRAALVM_HOME (GraalVM 25) before the Deder server starts
tools/block-certificates.sh
./deder/prepare.sh native
deder exec -t graalvmNativeImage -m hardwood-cli-native
deder exec -t test -m hardwood-cli-test %.Native%IT         # need Docker
```

## Timings

2027-01-01, Hardwood `7b0f7da5`, Deder 0.29.0, 10-core Mac with 16 GB, JDK 25, Maven 3.10.3 with the project's own `-T 1C`, the Maven Daemon (`mvnd`) 1.1.0 with the same Maven. Dependencies already downloaded, one build at a time, no other builds running, median of 3 runs (range).

| | Maven | mvnd | Deder |
|---|---|---|---|
| Clean build + unit tests | 49.5s (48.8–52.0) | 45.2s (45.1–46.0) | 45.4s (45.2–47.2), 54.3s (54.0–54.4) if the server has to start |
| Compile, nothing changed | 10.0s (10.0–10.0) | 6.5s (6.5–6.6) | 0.3s (0.3–0.3) |
| Compile after changing a method body in `core` | 12.0s (11.8–12.2) | 7.9s (7.9–8.0) | 1.0s (1.0–1.2) |
| The same, then one test class (83 tests) | 12.2s (12.2–12.3) | 8.6s (8.6–9.2) | 2.9s (2.9–2.9) |

How they were measured:

- Maven and mvnd: `verify -DsplitCoreTests -DskipITs` for the clean build, `test-compile -DsplitCoreTests`, and `test -pl core -am -Dtest=...`. All with `-Dlicense.skip -Dimpsort.skip -Denforcer.skip`, because the Deder build doesn't have these checks.
- Deder: `deder exec -t test ...` as above for the clean build, `deder exec`, which also compiles the JMH benchmarks, and `deder exec -t test -m hardwood-core-test ...`.
- The daemon of mvnd and Deder's server were running, and had done one full build before. The time of `clean` isn't included.
- The rows with tests use `-Dmvnd.testProgress=false`. With mvnd's test progress, which is on by default, the clean build took 97.3s (90.4–97.9): mvnd 1.1.0 goes through all earlier tests of a module after each test, and `core` has 34,000.
- All of them run each module's tests in one JVM, 4 classes at a time.
- Not tried: Maven's build cache, which could make Maven and mvnd faster in the last three rows.

## Differences from the Maven build

- Missing: license and import order checks, formatting, enforcer rules, the CLI distribution archive, the end-to-end performance tests, and `WriteCoverageVerdictTest` (5 tests), which needs a second test run with its own system property.
- Unused imports are a separate check, and the build doesn't remove them by itself. `RowWriterRoundTripTest` is left out, because google-java-format crashes on it.
- `fuzz` depends on `core`'s tests instead of compiling a few of their files.
- The published classes are identical to Maven's. The JARs lack `package-info.class` files, `META-INF/maven` and some manifest attributes.
- The published POMs list optional dependencies as `provided`, and import the BOMs of the whole build.
- `build-info.properties` comes from the build-info plugin, without the flag for uncommitted changes. `BuildInfo.java` reads the keys of both builds.
- `slf4j-api` is pinned for the CLI: Maven takes the nearest version of a library, Deder the highest.
