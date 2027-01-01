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

2026-12-29, Hardwood `7b0f7da5`, Deder early-access (`f3c42362` for the clean build, `9ba07a68` for the rest), 10-core Mac with 16 GB, JDK 25, Maven 3.10.3 with the project's own `-T 1C`. Dependencies already downloaded, one build at a time, median of 3 runs (range). Other programs were running, so small differences mean nothing.

| | Maven | Deder |
|---|---|---|
| Clean build + unit tests | 49.7s (49.4–50.9) | 48.0s (47.9–48.1), 56.5s (55.6–56.7) if the server has to start |
| Compile, nothing changed | 11.4s (10.6–12.2) | 0.8s (0.4–0.9) |
| Compile after changing a method body in `core` | 12.8s (12.7–13.1) | 1.5s (1.0–1.5) |
| The same, then one test class (83 tests) | 13.2s (12.7–15.6) | 3.6s (3.5–3.7) |

How they were measured:

- Clean build: `./mvnw verify -DsplitCoreTests -DskipITs`, with the license, import order and enforcer checks, which the Deder build doesn't have. In an earlier series Maven took 53.9s with them and 53.0s without.
- The other rows are without those checks: `./mvnw test-compile -DsplitCoreTests`, and `./mvnw test -pl core -am -Dtest=...`. Deder's server was running.
- Both run each module's tests in one JVM, 4 classes at a time.
- Not tried: the Maven Daemon (`mvnd`) and Maven's build cache, which could make Maven faster in the last three rows.

## Differences from the Maven build

- Missing: license and import order checks, formatting, enforcer rules, the CLI distribution archive, the end-to-end performance tests, and `WriteCoverageVerdictTest` (5 tests), which needs a second test run with its own system property.
- Unused imports are a separate check, and the build doesn't remove them by itself. `RowWriterRoundTripTest` is left out, because google-java-format crashes on it.
- `fuzz` depends on `core`'s tests instead of compiling a few of their files.
- The published classes are identical to Maven's. The JARs lack `package-info.class` files, `META-INF/maven` and some manifest attributes.
- The published POMs list optional dependencies as `provided`, and import the BOMs of the whole build.
- `build-info.properties` comes from the build-info plugin, without the flag for uncommitted changes. `BuildInfo.java` reads the keys of both builds.
- `slf4j-api` is pinned for the CLI: Maven takes the nearest version of a library, Deder the highest.
