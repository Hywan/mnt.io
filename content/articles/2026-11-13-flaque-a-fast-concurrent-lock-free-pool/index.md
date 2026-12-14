+++
title = "`flaque`, a fast, concurrent, lock-free, and sometimes wait-free, pool implementation"
date = "2026-11-13"
description = "I present `flaque`, a pool implementation I'm developing that is fast, lock-free and wait-free. I compare it with `deadpool`: `flaque` is on average 1.7 times faster! I had the chance to replace `deadpool` by `flaque` in the Matrix Rust SDK, and we saw performance improvements from 7% up to 69%!"
draft = true
[taxonomies]
keywords = ["data structure", "rust", "non-blocking"]
[extra]
table_of_contents = true
pinned = true
+++

Over the last couple of months, in my spare time, I have become
<del>obsessed with</del><ins>passionate about</ins> concurrent, non-blocking data
structures. To learn and to experiment, I picked a project I have had in mind for
a while: A pool implementation. Today, I'm thrilled to announce I'm releasing
[`flaque`], a fast, concurrent, lock-free, and sometimes wait-free, pool
implementation.

{{ <hr /> }}

A _pool_ is a limited-sized collection of _objects_. When an object is fetched
from the pool, the number of available objects decreases by one. Once the
fetched object is dropped, it goes back into the _pool_, and the number of
available objects increases by one. Being as fast as possible, avoiding
blocking, and, whenever possible, avoiding waiting, is the name of the game.

This project sounded “marked out” enough to be a nice playground. <q>Simple
project</q> was I thinking; how naive I was. Nevertheless, to start off,
with the hope of drawing you in, let's talk about results.

## Results

When talking pool implementations in Rust, the elephant in the room is
[`deadpool`], perhaps the most popular library[^deadpool-downloads].
Coincidentally, the [Matrix Rust SDK uses it][matrix-rust-sdk-uses-deadpool].
Simultaneously, I'm sponsored by [Element] to work on the [Matrix Rust
SDK][`matrix-rust-sdk`]. Not only I can write benchmarks for `flaque` itself,
but I can have real life results from an SDK used by real applications with
millions of users (from [Element X], [Fractal] and others) on various devices!

In the past, we tried to address some `deadpool`'s performance
issues[^matrix-rust-sdk#pr/5841] or bugs[^deadpool#pr/461][^deadpool#pr/453],
but we knew other problems were still present, which was one of the motivations
for me to work on `flaque`.

Anyway, it's time to benchmark `flaque` vs. `deadpool`.

### Micro Benchmarks

The most common case is to get an object by waiting for one to be available, then
later drop the object, making it available in the pool again, i.e. running the
following code:

```rust
let object = pool.get().await;
// Do something with `object`.
drop(object);
```

I varied the pool size, the number of readers, and the number of threads. For
each point in this matrix, the benchmarks compute the time in milliseconds,
and the throughput in millions of objects per second. The results cover
3 scenarios:

1. **No contention** — a pool of size 16, with 8 readers: there are ½ readers
   per object. There is absolutely no contention in this scenario.
2. **High contention on a small pool** — a pool of size 16, with 2048 readers:
   there are 128 readers per object. We have a contention on this pool, and the
   pool is quite small.
3. **High contention on a large pool** — a pool of size 512, with 1 million
   readers: there are 2048 readers per object. We still have contention on this
   pool, and the pool is large. It's interesting to measure how the pool
   supports pressure depending on its size.

Now, the big table.

<figure>

<div class="overflow-inline">
<table class="cell-numeric">
<thead>
  <tr>
    <th colspan="3"></th>
    <th scope="col" colspan="12">Number of threads</th>
  </tr>
  <tr>
    <th scope="col" rowspan="2">Pool size</th>
    <th scope="col" rowspan="2">Number of readers</th>
    <th scope="col" rowspan="2">Library</th>
    <th scope="col" colspan="6">Time (ms)</th>
    <th scope="col" colspan="6">Throughput (M<sub>object</sub>/sec)</th>
  </tr>
  <tr>
    <th scope="col">1</th>
    <th scope="col">2</th>
    <th scope="col">4</th>
    <th scope="col">8</th>
    <th scope="col">16</th>
    <th scope="col">32</th>
    <th scope="col">1</th>
    <th scope="col">2</th>
    <th scope="col">4</th>
    <th scope="col">8</th>
    <th scope="col">16</th>
    <th scope="col">32</th>
  </tr>
</thead>
<tbody>
  <tr>
    <th scope="row" rowspan="3">16 (small)</th>
    <th scope="row" rowspan="3">
      8
      (2<sup>3</sup>)
    </th>
    <th scope="row"><code>flaque</code></th>
    <td>0.00203</td>
    <td>0.00205</td>
    <td>0.00215</td>
    <td>0.00227</td>
    <td></td>
    <td></td>
    <td>3.94</td>
    <td>3.90</td>
    <td>3.72</td>
    <td>3.52</td>
    <td></td>
    <td></td>
  </tr>
  <tr>
    <th scope="row"><code>deadpool</code></th>
    <td>0.00286</td>
    <td>0.00292</td>
    <td>0.00322</td>
    <td>0.00333</td>
    <td></td>
    <td></td>
    <td>2.79</td>
    <td>2.74</td>
    <td>2.48</td>
    <td>2.41</td>
    <td></td>
    <td></td>
  </tr>
  <tr>
    <th scope="row"><em>speed up</em></th>
    <td><em>1.40</em></td>
    <td><em>1.40</em></td>
    <td><em>1.50</em></td>
    <td><em>1.50</em></td>
    <td></td>
    <td></td>
    <td><em>1.40</em></td>
    <td><em>1.40</em></td>
    <td><em>1.50</em></td>
    <td><em>1.50</em></td>
    <td></td>
    <td></td>
  </tr>
  <tr>
    <th scope="row" rowspan="3">16 (small)</th>
    <th scope="row" rowspan="3">
      2048
      (2<sup>11</sup>)
    </th>
    <th scope="row"><code>flaque</code></th>
    <td>0.81</td>
    <td>0.93</td>
    <td>1.27</td>
    <td>2.45</td>
    <td>2.73</td>
    <td>2.99</td>
    <td>5.08</td>
    <td>4.41</td>
    <td>3.21</td>
    <td>1.67</td>
    <td>1.50</td>
    <td>1.37</td>
  </tr>
  <tr>
    <th scope="row"><code>deadpool</code></th>
    <td>1.51</td>
    <td>1.82</td>
    <td>2.13</td>
    <td>3.31</td>
    <td>5.41</td>
    <td>6.40</td>
    <td>2.71</td>
    <td>2.25</td>
    <td>1.92</td>
    <td>1.23</td>
    <td>0.76</td>
    <td>0.640</td>
  </tr>
  <tr>
    <th scope="row"><em>speed up</em></th>
    <td><em>1.90</em></td>
    <td><em>2.00</em></td>
    <td><em>1.70</em></td>
    <td><em>1.40</em></td>
    <td><em>2.00</em></td>
    <td><em>2.10</em></td>
    <td><em>1.90</em></td>
    <td><em>2.00</em></td>
    <td><em>1.70</em></td>
    <td><em>1.40</em></td>
    <td><em>2.00</em></td>
    <td><em>2.10</em></td>
  </tr>
  <tr>
    <th scope="row" rowspan="3">512 (large)</th>
    <th scope="row" rowspan="3">
      1'048'576
      (2<sup>20</sup>)
    </th>
    <th scope="row"><code>flaque</code></th>
    <td>363.35</td>
    <td>420.59</td>
    <td>588.70</td>
    <td>971.94</td>
    <td>976.48</td>
    <td>1035.40</td>
    <td>5.77</td>
    <td>4.99</td>
    <td>3.56</td>
    <td>2.16</td>
    <td>2.15</td>
    <td>2.03</td>
  </tr>
  <tr>
    <th scope="row"><code>deadpool</code></th>
    <td>705.07</td>
    <td>850.66</td>
    <td>1030.10</td>
    <td>1571.30</td>
    <td>1661.30</td>
    <td>1684.20</td>
    <td>2.97</td>
    <td>2.47</td>
    <td>2.04</td>
    <td>1.33</td>
    <td>1.26</td>
    <td>1.25</td>
  </tr>
  <tr>
    <th scope="row"><em>speed up</em></th>
    <td><em>1.90</em></td>
    <td><em>2.00</em></td>
    <td><em>1.70</em></td>
    <td><em>1.60</em></td>
    <td><em>1.70</em></td>
    <td><em>1.60</em></td>
    <td><em>1.90</em></td>
    <td><em>2.00</em></td>
    <td><em>1.70</em></td>
    <td><em>1.60</em></td>
    <td><em>1.70</em></td>
    <td><em>1.60</em></td>
  </tr>
</tbody>
</table>
</div>

<figcaption>

_Pool size_ and _Number of readers_ define the 3 scenarios: _No contention_,
_High contention on a small pool_, and _High contention on a large pool_. For
each scenario, a _speed up_ row is added to compare `flaque` and `deadpool`.

On average, `flaque` is 1.7 times faster than `deadpool`. It is between 1.9 to
2.1 times faster in 30% of cases. **`flaque` is always faster than `deadpool`**.
At worse, it is only 1.4 times faster.

</figcaption>

</figure>

I was extremely surprised and happy by these results! When improving
performance, winning 1% is already huge, but 200%… is… unhoped-for!

### Benchmarks

I've written a patch[^matrix-rust-sdk#pr/7615] to replace `deadpool` by `flaque`
inside the `matrix-sdk-sqlite` crate, part of the Matrix Rust SDK project. It
allowed me to run benchmarks from the entire SDK to see how impactful `flaque`
is.

I will save you a big table with many details. Instead, let's see the relative
changes in time and throughput for many of the benchmarks. The _Group_,
_Benchmark_ and _Parameters_ columns do not really matter in our context: the
important bits are the _Change in time_ and _Change in throughput_ columns.

<figure>

<div class="overflow-inline">
<table class="cell-numeric">
<thead>
  <tr>
    <th scope="col">Group</th>
    <th scope="col">Benchmark</th>
    <th scope="col">Parameters</th>
    <th scope="col">Change in time</th>
    <th scope="col">Change in throughput</th>
  </tr>
</thead>
<tbody>
  <tr>
    <th scope="row" rowspan="3">Event Cache: room updates</th>
    <th scope="row" rowspan="3">Find event relations</th>
    <th>10 events</th>
    <td>-56%</td>
    <td>+127%</td>
  </tr>
  <tr>
    <th>100 events</th>
    <td>-48%</td>
    <td>+92%</td>
  </tr>
  <tr>
    <th>1000 events</th>
    <td>-56%</td>
    <td>+126%</td>
  </tr>
  <tr>
    <th scope="row" rowspan="6">Event Cache: thread read receipts</th>
    <th scope="row" rowspan="2">Known threads, other receipts</th>
    <th>10 threads</th>
    <td>-31%</td>
    <td>+44%</td>
  </tr>
  <tr>
    <th>100 threads</th>
    <td>-13%</td>
    <td>+15%</td>
  </tr>
  <tr>
    <th scope="row" rowspan="2">Known threads, own receipts</th>
    <th>10 threads</th>
    <td>-46%</td>
    <td>+86%</td>
  </tr>
  <tr>
    <th>100 threads</th>
    <td>-42%</td>
    <td>+72%</td>
  </tr>
  <tr>
    <th scope="row" rowspan="2">Unknown threads, other receipts</th>
    <th>10 threads</th>
    <td>-32%</td>
    <td>+47%</td>
  </tr>
  <tr>
    <th>100 threads</th>
    <td>-16%</td>
    <td>+19%</td>
  </tr>
  <tr>
    <th scope="row" rowspan="2">Event Cache: thread read receipts, first sync</th>
    <th scope="row" rowspan="2">Unknown threads, own receipts</th>
    <th>100 threads</th>
    <td>-36%</td>
    <td>+56%</td>
  </tr>
  <tr>
    <th>600 threads</th>
    <td>-69%</td>
    <td>+223%</td>
  </tr>
  <tr>
    <th scope="row" rowspan="4">LinkedChunk: reading</th>
    <th scope="row" rowspan="4">Lazy loader</th>
    <th>10 chunks</th>
    <td>-40%</td>
    <td>+67%</td>
  </tr>
  <tr>
    <th>100 chunks</th>
    <td>-21%</td>
    <td>+26%</td>
  </tr>
  <tr>
    <th>1000 chunks</th>
    <td>-14%</td>
    <td>+16%</td>
  </tr>
  <tr>
    <th>10'000 chunks</th>
    <td>-8%</td>
    <td>+8%</td>
  </tr>
  <tr>
    <th scope="row" rowspan="4">RoomList</th>
    <th scope="row" rowspan="4">Create</th>
    <th>1000 rooms × 1000 events</th>
    <td>-7%</td>
    <td>+6%</td>
  </tr>
</tbody>
</table>
</div>

<figcaption>

For benchmarks that put pressure on the database (here, SQLite), changes
range from -30% to -60%. For benchmarks that involve more “Rust code”, i.e.
where the database relatively represents a smaller portion of the code being
analysed, changes range from -7% to -16%.

The _RoomList_ benchmark is close to real edge cases. Finding a -7% difference
is huge. The _Event Cache: thread read receipts, first sync_ benchmark
mimics a real use case that many users experience. Finding a -36% to -69%
difference was unexpected and very welcome. They represent real changes for
real applications.

</figcaption>

</figure>

I'm not sharing all the benchmarks (the patch contains all the details) but,
well, at this point, I reckon you got the idea: **`flaque` is faster than
`deadpool` by a significant margin**.

## Installation

`flaque` is a regular normal Rust crate (a library), available on
[crates.io][crates.io#flaque]. To add `flaque` to a Rust project, one can use
the following command:

```shell
$ cargo add flaque
    Updating crates.io index
      Adding flaque v0.3.2 to dependencies
    Updating crates.io index
```

There we are, ready to have fun!

## Presentation

`flaque` is a pool implementation. The pool has a fixed size —derived from
a _desired_ size—. The fixed size is a power of 2 with a minimum of 8
(<math><msup><mn>2</mn><mn>3</mn></msup></math>). The pool also creates objects
lazily, on-demand, with an _object builder_. It can either be synchronous or
asynchronous, and either fallible (i.e. it can return a `Result`) or infallible.
This is reflected in the constructor of [`Pool`][`flaque::Pool`]:

- [`new(desired_size: usize, builder: B)`][`flaque::Pool::new`] where [`B:
  SyncBuilder<T>`][`flaque::SyncBuilder`] builds a pool with a synchronous
  object builder,
- [`new_with_async_builder(desired_size: usize, builder
  B)`][`flaque::Pool::new_with_async_builder`] where [`B:
  AsyncBuilder<T>`][`flaque::AsyncBuilder`] builds a pool with an asynchronous
  object builder.

To know the final size computed by the pool, one can use the
[`size`][`flaque::Pool::size`] method.

Here is how it looks:

```rust
use flaque::Pool;

// Let's define what the pool will hold.
struct T {
    x: u8,
}

impl Default for T {
    fn default() -> Self {
        Self { x: 0 }
    }
}

// Let's create the pool: capacity of 8, and the synchronous infallible
// builder for the `T`s.
let pool = Pool::new(8, T::default);
```

Then comes the classical operations: [`try_get`][`flaque::Pool::try_get`] and
[`get`][`flaque::Pool::get`]!

```rust
// Let's try to get an object from the pool.
let Ok(object_0) = pool.try_get() else { /* … */ };

// Or, let's wait to get an object from the pool.
let object_1 = pool.get().await;
```

`try_get` immediately returns `Ok(object)` if one is available in the pool,
`Err(_)` otherwise. It also errors if the pool is closed, or if the builder
fails to build an object. If the object builder is asynchronous, `try_get`
becomes asynchronous, but fetching the object is always immediate and
synchronous: only the “object building” phase is asynchronous, propagating to
the whole method signature.

`get` is different: It returns a future named `Get`, which resolves to
`Ok(object)` as soon as an object is available, `Err(_)` otherwise. Similarly to
`try_get`, it also errors if the pool is closed (before or after the method has
been called), or if the builder fails to build an object.

When an object is returned, it is wrapped in an [`Object`][`flaque::Object`] type. It will either
be freshly built from the builder, or “recycled”, i.e. an object that has
previously been acquired. Objects preserve their state across different fetches, even when recycled.

It is important to note that `Object` **owns** the real value `T`. `Object`
[`deref`][`Deref::deref`]s and [`deref_mut`][`DerefMut::deref_mut`]s to `T`.
`Object` doesn't hold a reference to the real value: it owns it.

When an `Object` is dropped, it is immediately returned to the pool. I want
to emphasise this detail: _immediately_. The process is synchronous, and the object is
immediately available to be fetched with `try_get`, a pending `Get` or a new
`Get`.

### Closing and Reopening

Another important feature that kept my brain busy for a while was _closing the
pool_. Once the pool is closed, it can be _reopened_. Thus, we have two methods:
`close` and `reopen`. Accurately implementing them in a non-blocking way was
quite a challenge. They behave like this:

- `close` returns a future named `Close`,
- `Close` resolves immediately once all objects have been returned in the pool.

A fundamental part of the solution is the following:

- `close` takes ownership of the pool (!),
- the pool is returned back by the future once resolved.

This guarantees that it is impossible to reopen the pool, and to fetch new
objects, while waiting for all objects to be returned to the pool.

Relying on the Rust borrow checker helped a lot to solve this delicate
problem. Let's see an example:

```rust
use std::thread::spawn;

// Create a pool.
let pool = Pool::new(8, T::default);

// Fetch 2 objects, and send them in threads for example.
let object_0 = pool.try_get().unwrap();
let object_1 = pool.try_get().unwrap();

spawn(move || {
    // Do something with `object_0`.
    let _ = object_0;
});

spawn(move || {
    // Do something with `object_1`.
    let _ = object_1;
});

// Close the pool and wait for all objects to return.
// Once done, we get `pool` back!
let pool = pool.close().await;
assert!(pool.is_closed());
```

Wh…

{% <comte> %}

Huh, this pattern is funny to read:

```rust
let pool = pool.close().await;
```

The signature of `Pool::close` is:

```rust
fn close(self) -> Close<T, B>
```

`Close` is a future that outputs… `Pool<T, B>`, precisely our pool!

```rust
impl<T, B> Future for Close<T, B> {
    type Output = Pool<T, B>;

    // …
}
```

Because `close` takes ownership of the pool, it's impossible for someone else to
use it. It's a great guarantee!

{% </comte> %}

<i>Taking a deep breath</i>, you interrupted me, _again_. I was about to
explain `close` in details, but I guess I should thank you.

Once `close` has resolved, one is free to call `reopen` to, well, reopen the
pool. That's pretty straightforward to use.

## Lock- and Wait-Free

Rapidly, before describing which `flaque` operation is lock-free or wait-free,
here are some definitions to give you an intuition about what lock-free
programming is and why we need it.

To improve _concurrency_ and _scalability_, we may want to eliminate or reduce
blocking, locking or waiting in some algorithms or data structures. On the one
hand, locks are simple primitives to use: they are actually very neat! `Mutex`,
`RwLock`, `Semaphore` and others, allow expressing different semantics about
critical sections of the code, i.e. how to _share a state_ between different
threads. On the other hand, problems can arise when we want to compose them, or
when we have many of them:

- When at least two locks wait on each other, nothing happens and the program
  waits forever: this is a _deadlock_. These kinds of situation are
  notoriously hard to detect or to prevent.
- Locks have a runtime cost. When a lock is on a hot execution path, there
  is a _contention_ accompanied by a performance penalty that can reduce the
  scalability of our program.

Listing all the pros and cons of locks is not relevant for this article. The main
idea is: it is a trade-off between _simplicity_, _safety_, and _scalability_.

Informally, there are three levels of “lock-freedom”, or three kinds of
“[non-blocking levels][non-blocking]”:

- **Obstruction-free** (weakest level): A thread is guaranteed to make progress as
  long as no other thread is doing anything. If another thread is failing, the
  current thread will continue to make progress. However, if two threads are sharing the
  same data structure, they may block each other (this is a deadlock). In
  this case they _are_ obstructed.
- **Lock-free**: If the current thread is waiting, it's because another thread
  is making progress (for some sensible definition of progress). So the system
  in general is always making progress. But this doesn't guarantee fairness: the
  current thread could wait forever, without making progress at all. In that case,
  the current thread is experiencing starvation. \
  All lock-free algorithms are obstruction-free, but not vice versa.
- **Wait-free** (strongest level): No thread ever waits. It guarantees there is
  no starvation, no deadlock, and a pleasant system-wide throughput. \
  All wait-free algorithms are lock-free, but not vice versa.

Lock-free algorithms rely on the ability of the CPU to do _atomic_ operations, i.e.
operations that cannot be “cut”. Each atomic _operation_ produces a result that
is simultaneously readable by all threads. Atomic _ordering_ defines the order
in which atomic operations are seen by which threads. See the [Opportunity to
Learn](#opportunity-to-learn) Section to learn more.

The `flaque` implementation is lock-free, and sometimes wait-free.

<figure>

| Operation       | Lock-free | Wait-free |
| --------------- | --------- | --------- |
| `Pool::try_get` | yes       | yes       |
| `Pool::get`     | yes       | no        |
| `Object::drop`  | yes       | yes       |
| `Pool::close`   | yes       | no        |
| `Pool::reopen`  | yes       | yes       |

<figcaption>

All operations provided by `flaque` are lock-free. Some of the operations are
wait-free. By definition, all wait-free operations are also lock-free.

</figcaption>

</figure>

- `Pool::try_get` is wait-free because it never blocks the pool and it never
  waits on the pool to try to acquire an object from it.
- `Pool::get` is lock-free because it never blocks the pool to acquire an
  object from it, but `get` _is designed_ to wait until an object becomes
  available.
- `Object::drop` is wait-free because an object returns back to the pool without
  blocking it or waiting on another operation to complete.
- `Pool::close` is lock-free because it never blocks and never waits on another
  operation or the pool to complete. However, it _is designed_ to wait on all
  objects to be returned to the pool before completing.

## Documentation

The code is abundantly documented, either with public documentation, or
inlined private documentation. Thanks to the Rust ecosystem, there is
[docs.rs/flaque][docs.rs#flaque] to find the documentation of `flaque` itself.

## Testing Approach

`flaque` is tested with [`miri`] and [Loom][`loom`]. Loom is an extremely
valuable tool for testing concurrent programs. In a nutshell, you write one or more tests,
then execute them with `loom`, using some types from the `loom`
crate instead of `core` or `std`, such as `UnsafeCell`, `Arc`, `mpsc::Sender`,
`mpsc::Receiver` and so on. Loom finds bugs for you automatically.

{% <procureur> %}

Loom is a tool for testing concurrent programs.

At a high level, it runs tests many times, permuting the possible concurrent
executions of each test according to what constitutes valid executions under
the [C11 memory model]. It then uses state reduction techniques to avoid
combinatorial explosion of the number of possible executions.

Testing concurrent programs is challenging: concurrent strands of execution
can interleave in all sorts of ways, and each such interleaving might expose a
concurrency bug in the program. Some bugs may be so rare that they only occur
under a very small set of possible executions, and may not surface even if you
run the code millions or billions of times.

Loom provides a way to deterministically explore the various possible execution
permutations without relying on random executions. This allows you to write
tests that verify that your concurrent code is correct under all executions, not
just “most of the time”.

[C11 memory model]: https://en.cppreference.com/w/cpp/atomic/memory_order

{% </procureur> %}

Because Loom runs the code in a deterministic way, once a bug is found, it's
ridiculously easy to replay it. Loom is the only Rust tool I know that does this:
it guarantees to detect very complex bugs in a concurrent program… _if_ your
tests exhibit them. Tests can _never_ shows the absence of bugs: they are used to
ensure we are not introducing bugs. That's very different. Writing good tests is
a different topic I have some knowledge about[^my-research] but this article is
not the place to talk about it.

## Opportunity to Learn

I would like to encourage everyone to be curious and not to be intimidated by
learning new things. It is fascinating to discover new knowledge, to have a deeper
understanding of how things work, to take care and do things well, to learn by yourself, to
resolve problems by yourself. This is rewarding, and even if it's not perfect
(spoiler: it will never be perfect), it's yours, and you will be better at what
you do.

I've collected some useful resources connected to the topic of `flaque` that I
would like to share:

- [<cite>Rust Atomics and Locks — Low-Level Concurrency in
  Practise</cite>][mara-atomics], by Mara Bos. I bought the book to help her,
  but the book is also available online for free! This is the best resource
  I've found about atomics and locks. It is well-written and the examples perfectly
  illustrate the discourse.
- [<cite>Lock-Free Programming (or, Juggling Razor Blades)</cite>, part 1][sutter-part1]
  and [part 2][sutter-part2], by Herb Sutter, at the CppConf 2014. This is a clear
  and fun talk about lock-free programming that I highly recommend.
- [<cite>Lock-free Programming is Dead — Long Live Lock-free
  Programming!</cite>][pikus], by Fedor G Pikus, at C++Now 2026. This is an
  interesting talk showing that lock-free is not always the solution to
  performance problems, and that locking code can sometimes rival lock-free code, and more.

[`flaque`]: https://codeberg.org/hywan/flaque
[crates.io#flaque]: https://crates.io/crates/flaque
[docs.rs#flaque]: https://docs.rs/flaque
[`deadpool`]: https://github.com/deadpool-rs/deadpool/
[`matrix-rust-sdk`]: https://github.com/matrix-org/matrix-rust-sdk
[matrix-rust-sdk-uses-deadpool]: https://github.com/matrix-org/matrix-rust-sdk/blob/b93751e93da6949a6a8ef8ff0b2c1c8faacaf677/crates/matrix-sdk-sqlite/Cargo.toml#L35-L36
[Element]: https://element.io
[Element X]: https://element.io/en/app
[Fractal]: https://en.wikipedia.org/wiki/Fractal_(software)
[`flaque::Pool`]: https://docs.rs/flaque/0.3.2/flaque/struct.Pool.html
[`flaque::Pool::new`]: https://docs.rs/flaque/0.3.2/flaque/struct.Pool.html#method.new
[`flaque::Pool::new_with_async_builder`]: https://docs.rs/flaque/0.3.2/flaque/struct.Pool.html#method.new_with_async_builder
[`flaque::SyncBuilder`]: https://docs.rs/flaque/0.3.2/flaque/trait.SyncBuilder.html
[`flaque::AsyncBuilder`]: https://docs.rs/flaque/0.3.2/flaque/trait.AsyncBuilder.html
[`flaque::Pool::size`]: https://docs.rs/flaque/0.3.2/flaque/struct.Pool.html#method.size
[`flaque::Pool::try_get`]: https://docs.rs/flaque/0.3.2/flaque/struct.Pool.html#method.try_get
[`flaque::Pool::get`]: https://docs.rs/flaque/0.3.2/flaque/struct.Pool.html#method.get
[`flaque::Object`]: https://docs.rs/flaque/0.3.2/flaque/struct.Object.html
[`Deref::deref`]: https://doc.rust-lang.org/std/ops/trait.Deref.html
[`DerefMut::deref_mut`]: https://doc.rust-lang.org/std/ops/trait.DerefMut.html
[non-blocking]: https://en.wikipedia.org/wiki/Non-blocking_algorithm
[`miri`]: https://github.com/rust-lang/miri
[`loom`]: https://docs.rs/loom/
[mara-atomics]: https://mara.nl/atomics/
[sutter-part1]: https://www.youtube.com/watch?v=c1gO9aB9nbs&list=PLOkMRkzDhWGX_4YWI4ZYGbwFPqKnDRudf&index=13
[sutter-part2]: https://www.youtube.com/watch?v=CmxkPChOcvw&list=PLOkMRkzDhWGX_4YWI4ZYGbwFPqKnDRudf&index=12 "Lock-Free Programming (or, Juggling Razor Blades), part 2"
[pikus]: https://www.youtube.com/watch?v=UdKqfQ3a_sY&list=PLOkMRkzDhWGX_4YWI4ZYGbwFPqKnDRudf&index=5

[^deadpool-downloads]: [The project has 192 million
    downloads](https://crates.io/crates/deadpool) at the time of writing.
[^matrix-rust-sdk#pr/5841]: <cite>Replace `deadpool-sqlite` by our own
    implementation
    ([`matrix-rust-sdk` PR #5841](https://github.com/matrix-org/matrix-rust-sdk/pull/5841))</cite>.
[^deadpool#pr/461]: <cite>Fix a panic when calling `JoinError::into_panic`
    ([`deadpool` PR #461](https://github.com/deadpool-rs/deadpool/pull/461))</cite>.
[^deadpool#pr/453]: <cite>Remove a double call to `PoolBuilder::runtime`
    ([`deadpool` PR #453](https://github.com/deadpool-rs/deadpool/pull/453))</cite>.
[^matrix-rust-sdk#pr/7615]: <cite>Replace `deadpool` by `flaque`
    ([`matrix-rust-sdk` PR #7615](https://github.com/matrix-org/matrix-rust-sdk/pull/7615))</cite>.
[^my-research]: [See my research articles about Automatic Test
    Generation](https://dblp.org/pid/70/10366).
