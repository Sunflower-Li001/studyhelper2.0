import { SerialConnectionForm } from '../components/SerialConnectionForm';
@Entry
@Component
struct ClientSerialPage {
  build() { Column() { SerialConnectionForm({ role: 'client' }) }.width('100%').height('100%') }
}
