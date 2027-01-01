# Lira

Программный код Lira, включая сайт, распространяется по лицензии MIT (см. LICENSE). Название и фирменная символика не дают права выдавать другую сборку за официальную. Иллюстрации, пиксельный персонаж и знак можно воспроизводить в составе Lira, её сборок, документации и форков с указанием проекта. Для использования персонажа или знака как бренда другого продукта нужно отдельное разрешение правообладателя.

## Распознавание

- [sherpa-onnx v2.0.4](https://github.com/k2-fsa/sherpa-onnx/tree/v2.0.4), Apache-2.0. Файл api.h соответствует sherpa-onnx/c-api/c-api.h, Copyright (c) 2023 Xiaomi Corporation. Сборка использует официальные библиотеки для macOS arm64 без синтеза речи.
- [ONNX Runtime 1.28.2](https://github.com/microsoft/onnxruntime/tree/v1.28.2), MIT, Microsoft Corporation. Сторонние уведомления включены в onnxruntime-ThirdPartyNotices.txt.
- Тексты лицензий поставляются в ThirdParty и внутри приложения в Contents/Resources/Licenses. Уведомления для зависимостей sherpa-onnx приведены в sherpa-onnx-dependencies.txt. Для Eigen доступен [исходный код версии 5.0.1](https://gitlab.com/libeigen/eigen/-/tree/5.0.1) под MPL-2.0.

## Сайт

Обложка, кадры ролика и снимки интерфейса находятся в `landing/public/media`. Лицензии Inter, Phosphor, React и Three.js собраны в [landing/public/licenses](landing/public/licenses/). Three.js используется при создании ролика. Фоновые иллюстрации подготовлены с помощью GPT Image.

## Модели

Файлы моделей не входят в репозиторий и DMG. Каждая модель имеет отдельные условия. Адреса репозиториев и ревизии для загрузки приведены в Models.json. Каталог использует конвертации sherpa-onnx с Hugging Face для [Parakeet](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3) и [Whisper](https://github.com/openai/whisper). Lira может использовать совместимые файлы из стороннего каталога в режиме чтения.

## Угу

TinyASR © Telegram / tinyasr contributors, Apache-2.0. https://github.com/dkaraush/tinyasr (82df8aaa266baacd80f54f80459028dd24e55b31). The runtime is statically linked. Model and detector are downloaded separately from https://huggingface.co/TelegramMessenger/TinyASR. See ThirdParty/TinyASR-LICENSE.txt.
Onest is distributed under the SIL Open Font License, see ThirdParty/Onest-LICENSE.txt.
