# Building Hardwood with Deder

An experiment: [Hardwood](https://github.com/hardwood-hq/hardwood) built with [Deder](https://sake92.github.io/deder), next to its Maven build. Not affiliated with the Hardwood project.

## Setup

- JDK 25 as `JAVA_HOME`
- A Deder build newer than 0.28.0, with https://github.com/sake92/deder/pull/190, 191 and 192. `PklProject` expects Deder's repository in `../../sake92/deder`; build it there with `deder exec -t assembly -m server -m test-runner`.
- The [japicmp plugin](https://github.com/sake92/deder-plugins), not released yet: in its repository run `deder exec -t publishLocal -m deder-japicmp`. `deder/JapicmpPlugin.pkl` is a copy of its schema.
- `.deder/server.properties` with the options ErrorProne and the Vector API need, `JAVA_OPTS` on one line:

```properties
localPath=../../sake92/deder/.deder/out/server/assembly/out.jar
testRunnerLocalPath=../../sake92/deder/.deder/out/test-runner/assembly/out.jar
JAVA_OPTS=--add-modules=jdk.incubator.vector --add-exports=jdk.compiler/com.sun.tools.javac.api=ALL-UNNAMED --add-exports=jdk.compiler/com.sun.tools.javac.file=ALL-UNNAMED --add-exports=jdk.compiler/com.sun.tools.javac.main=ALL-UNNAMED --add-exports=jdk.compiler/com.sun.tools.javac.model=ALL-UNNAMED --add-exports=jdk.compiler/com.sun.tools.javac.parser=ALL-UNNAMED --add-exports=jdk.compiler/com.sun.tools.javac.processing=ALL-UNNAMED --add-exports=jdk.compiler/com.sun.tools.javac.tree=ALL-UNNAMED --add-exports=jdk.compiler/com.sun.tools.javac.util=ALL-UNNAMED --add-opens=jdk.compiler/com.sun.tools.javac.code=ALL-UNNAMED --add-opens=jdk.compiler/com.sun.tools.javac.comp=ALL-UNNAMED
```

## Commands

```shell
./deder/prepare.sh                                          # build-info.properties, protoc, japicmp plugin; run once, and after commits
deder exec                                                  # compile everything
deder exec -t test %Test ~%.WriteCoverageVerdictTest        # unit tests
deder exec -t test %IT -- --exclude-tags=native             # integration tests, need Docker
deder exec -t publishLocal                                  # into .deder-generated/m2
deder exec -t japicmpReport -m hardwood-api-report          # API changes since 1.1.0.Final, like tools/api-report.sh

# native CLI: set GRAALVM_HOME (GraalVM 25) before the Deder server starts
tools/block-certificates.sh
./deder/prepare.sh native
deder exec -t graalvmNativeImage -m hardwood-cli-native
deder exec -t test -m hardwood-cli-test %.Native%IT         # need Docker
```

## Timings

2026-12-29, Hardwood `f93d6779`, 10-core Mac with 16 GB, JDK 25, Maven 3.10.3 with the project's own `-T 1C`. Dependencies already downloaded, one build at a time, median of 3 runs (range).

| | Maven | Deder |
|---|---|---|
| Clean build + unit tests | 53.9s (53.7–55.5) | 46.6s (46.3–47.9), 54.6s (54.1–57.3) if the server has to start |
| Compile, nothing changed | 10.1s (10.0–10.2) | 0.7s (0.3–0.7) |
| Compile after changing a method body in `core` | 12.0s (11.9–12.2) | 0.9s (0.9–1.1) |
| The same, then one test class (83 tests) | 12.6s (12.6–13.2) | 3.4s (3.4–3.5) |

How they were measured:

- Clean build: `./mvnw verify -DsplitCoreTests -DskipITs`. Without the license, import order and enforcer checks, which the Deder build doesn't have, Maven took 53.0s (52.4–60.1).
- The other rows are without those checks: `./mvnw test-compile -DsplitCoreTests`, and `./mvnw test -pl core -am -Dtest=...`. Deder's server was running.
- Both run each module's tests in one JVM, 4 classes at a time.
- Not tried: the Maven Daemon (`mvnd`) and Maven's build cache, which could make Maven faster in the last three rows.

## Differences from the Maven build

- Missing: license and import order checks, formatting, enforcer rules, the CLI distribution archive, `performance-testing`, and `WriteCoverageVerdictTest` (5 tests), which needs a second test run with its own system property.
- `fuzz` depends on `core`'s tests instead of compiling a few of their files.
- The published classes are identical to Maven's. The JARs lack `package-info.class` files, `META-INF/maven` and some manifest attributes.
- The published POMs list optional dependencies as `provided`, and import the BOMs of the whole build.
- `slf4j-api` is pinned for the CLI: Maven takes the nearest version of a library, Deder the highest.
