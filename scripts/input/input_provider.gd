class_name InputProvider
extends RefCounted
## Базовый интерфейс (абстрактный контракт) источника ввода для одного бойца.
##
## Аналогия с фронтендом: TypeScript-интерфейс `interface InputProvider { poll(tick: number): InputFrame }`.
## Сегодня используем LocalInputProvider (клавиатура), завтра сможем подставить
## NetworkInputProvider (онлайн), AIInputProvider (бот) или ReplayInputProvider (реплей),
## не меняя ни строчки в Fighter и MatchController.


## Возвращает InputFrame для указанного физического тика.
func poll(tick: int) -> InputFrame:
	return InputFrame.new(InputFrame.ButtonFlag.NONE, InputFrame.ButtonFlag.NONE, tick)
