/// Shared load-state enum. Several features import it from this path
/// (`show LoadState`), so it stays here although the dashboard history now
/// lives in `IotCubit`.
enum LoadState { initial, loading, loaded, error }
