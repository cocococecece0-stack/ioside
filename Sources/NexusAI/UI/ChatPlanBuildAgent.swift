import Foundation

/// Chat work modes in the spirit of OpenCode v2 (ask / plan / build).
/// Mutating tools are only executed in build mode; plan mode never writes.
enum ChatAgentWorkMode: String, CaseIterable, Identifiable {
    case ask = "Чат"
    case plan = "План"
    case build = "Билд"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .ask: return "bubble.left"
        case .plan: return "list.bullet.rectangle"
        case .build: return "hammer.fill"
        }
    }

    var systemInstruction: String {
        switch self {
        case .ask:
            return "Ты помощник разработчика в мобильной IDE IIde. Отвечай кратко и по делу на русском языке. Если приводишь код, оформляй его в блоке ```<язык> ... ```."
        case .plan:
            return """
            Ты работаешь в режиме ПЛАН (Plan) внутри мобильной IDE IIde.
            Правила:
            1. Изучи структуру проекта из контекста и составь чёткий пошаговый план: файлы, архитектура, риски, проверка.
            2. НЕ создавай, НЕ изменяй и НЕ удаляй файлы и не запускай команды записи.
            3. В конце предложи переключиться в режим «Билд» для выполнения плана.
            Отвечай по-русски.
            """
        case .build:
            return """
            Ты работаешь в режиме БИЛД (Build) как автономный инженер внутри мобильной IDE IIde.
            Правила:
            1. Действуй автономно над активным проектом: читай файлы и создавай/меняй нужные файлы.
            2. Для записи файла ответь ОДНИМ JSON-объектом формата:
               {"steps":[{"title":"..."}],"tool":{"name":"write_file","args":{"path":"...","text":"..."}},"final":"..."}
               Инструменты: list_directory, read_file, write_file, create_file, edit_file (path, find, replace), search_files, delete_file, inspect_project, inspect_file, web_search (query), fetch_url (url), run_cli (command).
            3. Если по задаче нужен только текст или готовый код без записи — верни обычный ответ с кодом в блоке ```язык ... ``` (пользователь применит кнопками под блоком), а tool не заполняй.
            4. Если создаёшь веб-проект/игру, создай точку входа index.html и укажи команду run_cli с командой js или оставь код в блоке для превью.
            Пиши полный рабочий код без заглушек. Отвечай по-русски.
            """
        }
    }

    var allowsFileChanges: Bool { self != .plan }
}
