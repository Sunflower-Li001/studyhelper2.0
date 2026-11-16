import { SerialConnectionForm } from '../components/SerialConnectionForm';
@Entry
@Component
struct ServerSerialPage {
  build() { Column() { SerialConnectionForm({ role: 'server' }) }.width('100%').height('100%') }
}
